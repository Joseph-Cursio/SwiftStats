#!/usr/bin/env python3
"""Check a `swiftstats scan`'s coupling values independently (M7b done-when).

M7b design section 10.2-10.3. SwiftStats stores SwiftCodeMetrics' coupling
values on its own parse (`syntaxCoupling`, each record's `coupling`, the
module roll-ups) and, from step 6b, index type edges. This script re-derives
them without any of SwiftStats' Swift code: SwiftCodeMetrics runs in the
checker's own probe (`Scripts/coupling-probe/`, a package built only in
scratch copies), through the one-call `analyzeModule(ModuleInput, ...)`
path rather than SwiftStats' `analyzeFile` + `analyzeModule(name:...)`, and
every join, mapping and rule here is written from the design's words. Run
it as `python3 -I -B Scripts/coupling-check.py <mode> ...` with `TMPDIR`
outside the repository, so it writes no bytecode cache beside itself.

Modes (each is written in its plan step, before that step's real run):

  syntax <clone> <scan.json> --probe <binary> [--store <store>]
         [--snapshot <id>] [--probe-json <file>] [--table <file>] [--all]
      Step 3 (this file): the function part. Runs the probe on <clone>,
      checks that the probe's own describe gives the scan JSON's targets
      and files (T14), joins the probe's records to the scan's by (file,
      line, column + 3 on line 1 of a file with a byte order mark, kind)
      (design 3.1), and re-derives every record's `coupling` block from
      section 2.1-2.2's words: status, fan-out and its receiver split, the
      five parameter extras with subscript placement, and the common-
      coupling lists. Also the join warnings of section 3.1 and 2.1's
      `needs_module_pass` warning. With --store, the 25 v7 `function`
      columns of the snapshot must hold the same values (from step 5).
      Step 4 adds types, edges, cycles, import pairs, unresolved
      extensions, the module roll-ups and section 3.7's warnings.
  rows, edges, crosscheck, diff
      Written in steps 5, 6b, 7 and 8a.

Inputs this mode trusts (T7): from the scan JSON, each record's file,
range start, kind, key, parentKey and module, the targets' names and file
lists (checked against the probe's own describe), `configuration`'s
exclusions (which must be empty: the probe applies none) and
`metrics.swiftLintIgnoresCaseStatements` (passed to the probe as the one
MetricsOptions setting a scan takes from `.swiftlint.yml`, design 1.3).
Nothing else: every coupling value, every file assignment of a
SwiftCodeMetrics record and every byte order mark comes from the probe.
No file-scope fact from SwiftStats is used.

Readings of the design this mode makes where its words leave a choice are
listed in the step notes (`m7b-notes/m7b-03-checker.md`) and marked
"Reading" below.

Exit status: 0 when every check passes, 1 when one fails, 2 on bad input
(arguments, a probe that doesn't run, JSON that doesn't read).
"""

import argparse
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unicodedata
from collections import Counter, defaultdict

# Nothing here imports a local module, but `-B` may be forgotten.
sys.dont_write_bytecode = True

LISTED = 20
BYTE_ORDER_MARK_LENGTH = 3

# Design 2.1: SwiftCodeMetrics' receiver kinds (raw values) and their JSON
# names under `fanOut.byReceiver`, in the table's order.
RECEIVERS = [
    ("self", "self"),
    ("super", "super"),
    ("T", "type"),
    ("free", "free"),
    ("implicit", "implicit"),
    (".", "implicitMember"),
    ("chain", "chain"),
    ("?", "unknown"),
]
# Design 2.1: `parameters` JSON names and SwiftCodeMetrics' fields.
PARAMETERS = [
    ("defaulted", "defaultedParameterCount"),
    ("variadic", "variadicParameterCount"),
    ("inout", "inoutParameterCount"),
    ("closure", "closureParameterCount"),
    ("escapingClosure", "escapingClosureParameterCount"),
]
# Design 2.1: the five common-coupling lists, JSON name = SCM name.
COMMON = ["globals", "mutableGlobals", "statics", "mutableStatics", "singletons"]
# Design 2.1: SwiftCodeMetrics' status raw values and the stored ones.
STATUSES = {"computed": "computed", "not_applicable_kind": "notApplicable"}
# Design 7.1: the 25 v7 `function` columns, each with the flat JSON path
# of `coupling` it holds (see `flatten`), or a rule for the derived ones.
STORE_COLUMNS = (
    [("couplingStatus", "status"),
     ("fanOut", "fanOut.headline"),
     ("fanOutImplicitMember", "fanOut.implicitMember"),
     ("fanOutChained", "fanOut.chained"),
     ("distinctBaseNames", "fanOut.distinctBaseNames"),
     ("macroExpansions", "fanOut.macroExpansions")]
    + [("receiver" + name[0].upper() + name[1:], "fanOut.byReceiver." + name) for _, name in RECEIVERS]
    + [(name + "Parameters", "parameters." + name) for name, _ in PARAMETERS]
    + [("globalRefs", "common.globals#"),
       ("mutableGlobalRefs", "common.mutableGlobals#"),
       ("staticRefs", "common.statics#"),
       ("mutableStaticRefs", "common.mutableStatics#"),
       ("singletonRefs", "common.singletons#"),
       ("commonCouplingNames", "common")]
)


# --------------------------------------------------------------------------
# Small helpers


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(2)


def nfc(text):
    return unicodedata.normalize("NFC", text)


def nfc_order(text):
    """Design's `NFC.precedes`: NFC bytes, Unicode scalars breaking a tie."""
    return (nfc(text).encode("utf-8"), text)


def read_json(path, what):
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError) as error:
        fail(f"{what} {path} doesn't read: {error}")


class Verdict:
    """Prints sections and results; remembers whether any failed."""

    def __init__(self, show_all):
        self.show_all = show_all
        self.failed = False

    def section(self, title):
        print(f"\n== {title}")

    def result(self, name, ok, detail=""):
        self.failed |= not ok
        print(f"  [{'ok' if ok else 'FAIL'}] {name}" + (f": {detail}" if detail else ""))

    def info(self, text):
        print(f"  {text}")

    def listing(self, items):
        items = list(items)
        shown = items if self.show_all else items[:LISTED]
        for item in shown:
            print(f"      {item}")
        if len(shown) < len(items):
            print(f"      ... and {len(items) - len(shown)} more (--all lists them)")


# --------------------------------------------------------------------------
# The probe


def run_probe(args, scan):
    """The probe's JSON: read from --probe-json, or made by running --probe."""
    if args.probe_json:
        return read_json(args.probe_json, "probe output")
    if not args.probe:
        fail("syntax needs --probe <coupling-probe binary> (or --probe-json)")
    command = [args.probe, args.clone]
    if scan.get("metrics", {}).get("swiftLintIgnoresCaseStatements"):
        command.append("--ignores-case-statements")
    if args.table:
        command += ["--table", args.table]
    with tempfile.TemporaryDirectory(prefix="coupling-check-") as scratch:
        out = os.path.join(scratch, "probe.json")
        completed = subprocess.run(command + ["--output", out], capture_output=True, text=True)
        if completed.returncode != 0:
            fail(f"the probe failed (exit {completed.returncode}): {completed.stderr.strip()}")
        if args.keep_probe_json:
            with open(out, encoding="utf-8") as source, open(args.keep_probe_json, "w", encoding="utf-8") as target:
                target.write(source.read())
        return read_json(out, "probe output")


# --------------------------------------------------------------------------
# Inputs: versions, exclusions, targets and files


def check_inputs(verdict, scan, probe):
    verdict.section("inputs: the probe's describe, files and versions against the scan JSON")
    verdict.result("the probe's self-checks (per-file records equal the module pass's, files read)",
                   not probe["checks"], f"{len(probe['checks'])} failed" if probe["checks"] else
                   f"{sum(len(m['functions']) for m in probe['modules'])} records in {len(probe['modules'])} modules")
    verdict.listing(probe["checks"])

    metrics = scan.get("metrics", {})
    module_versions = {json.dumps(m["version"], sort_keys=True) for m in probe["modules"]}
    expected = {
        "library": probe["version"]["library"],
        "couplingDefinition": probe["version"].get("couplingDefinition"),
        "swiftSyntax": probe["version"]["swiftSyntax"],
        "platformTable": probe["platformTable"],
    }
    differences = [f"metrics.{key}: scan {metrics.get(key)!r}, probe {value!r}"
                   for key, value in expected.items() if metrics.get(key) != value]
    for version in module_versions:
        table = json.loads(version).get("platformTable")
        if table != probe["platformTable"]:
            differences.append(f"a module pass recorded platform table {table!r}, the probe passed {probe['platformTable']!r}")
    verdict.result("metrics: library, couplingDefinition, swiftSyntax, platformTable", not differences,
                   ", ".join(f"{k} {v}" for k, v in expected.items()) if not differences else "")
    verdict.listing(differences)

    configuration = scan.get("configuration", {})
    exclusions = (configuration.get("excluded") or []) + (configuration.get("excludedFiles") or [])
    verdict.result("the scan excludes no file (the probe applies no exclusion)", not exclusions,
                   ", ".join(exclusions))

    computed = [m["target"] for m in probe["modules"] if m["computedModuleName"]]
    verdict.result("describe gives every target's c99name", not computed, ", ".join(computed))

    scan_targets = {t["name"]: t for t in scan["targets"] if t.get("files")}
    probe_targets = {m["target"]: m for m in probe["modules"]}
    differences = []
    for name in sorted(set(scan_targets) | set(probe_targets)):
        if name not in probe_targets:
            differences.append(f"{name}: in the scan's targets, not the probe's describe")
            continue
        if name not in scan_targets:
            differences.append(f"{name}: in the probe's describe, not the scan's targets (or no files there)")
            continue
        mine = {f["path"] for f in probe_targets[name]["files"]}
        theirs = {nfc(path) for path in scan_targets[name]["files"]}
        for path in sorted(mine - theirs):
            differences.append(f"{name}: {path} described, not in the scan's files")
        for path in sorted(theirs - mine):
            differences.append(f"{name}: {path} in the scan's files, not described")
        if scan_targets[name].get("isTest") != probe_targets[name]["isTest"]:
            differences.append(f"{name}: isTest scan {scan_targets[name].get('isTest')}, describe {probe_targets[name]['isTest']}")
    listed = {nfc(f["path"]) for f in scan.get("files", [])}
    described = {f["path"] for m in probe["modules"] for f in m["files"]}
    differences += [f"{path}: in the scan's files list, described in no target" for path in sorted(listed - described)]
    differences += [f"{path}: described, not in the scan's files list" for path in sorted(described - listed)]
    verdict.result("the probe's describe gives the scan's targets and files (T14)", not differences,
                   f"{len(probe_targets)} targets, {len(described)} files" if not differences else "")
    verdict.listing(differences)
    unread = [f["path"] for m in probe["modules"] for f in m["files"] if not f["decoded"]]
    verdict.result("every file reads as UTF-8 in the probe", not unread, ", ".join(unread))


# --------------------------------------------------------------------------
# The function join (design 3.1)


class Join:
    """The probe's records joined to the scan's by position and kind."""

    def __init__(self, scan, probe):
        self.module_of_target = {m["target"]: m["module"] for m in probe["modules"]}
        bom = {f["path"] for m in probe["modules"] for f in m["files"] if f["byteOrderMark"]}
        self.scm = {}            # key -> probe record (with "target" added)
        self.scm_duplicates = []
        self.skipped = Counter()  # SCM records with no SwiftStats kind, by raw kind
        for module in probe["modules"]:
            for record in module["functions"]:
                record = dict(record, target=module["target"])
                if record.get("swiftStatsKind") is None:
                    self.skipped[record["kind"]] += 1
                    continue
                lines = record.get("lines")
                if lines is None:
                    self.scm_duplicates.append(f"{record['key']}: no line range")
                    continue
                column = lines["startColumn"]
                if lines["startLine"] == 1 and record["file"] in bom:
                    column += BYTE_ORDER_MARK_LENGTH
                key = (record["file"], lines["startLine"], column, record["swiftStatsKind"])
                if key in self.scm:
                    self.scm_duplicates.append(f"{key}: two SwiftCodeMetrics records")
                self.scm[key] = record
        self.records = scan["records"]
        self.by_key = {}
        self.record_duplicates = []
        self.position = {}
        for record in self.records:
            start = record["range"]["start"]
            position = (nfc(record["file"]), start["line"], start["column"], record["kind"])
            if position in self.position:
                self.record_duplicates.append(f"{position}: two SwiftStats records")
            self.position[position] = record
            if record["key"] in self.by_key:
                self.record_duplicates.append(f"{record['key']}: two SwiftStats records share the key")
            self.by_key[record["key"]] = record
        self.joined = {}          # SwiftStats key -> probe record
        for position, record in self.position.items():
            if position in self.scm:
                self.joined[record["key"]] = self.scm[position]
        joined_positions = {p for p in self.position if p in self.scm}
        self.unjoined_scm = [r for p, r in self.scm.items() if p not in joined_positions]
        self.accessors_of = defaultdict(list)
        for record in self.records:
            if record["kind"] == "accessor" and record.get("parentKey") is not None:
                self.accessors_of[record["parentKey"]].append(record)


def check_join(verdict, join):
    verdict.section("the function join (design 3.1)")
    verdict.result("join keys are unique on both sides", not join.scm_duplicates and not join.record_duplicates,
                   f"{len(join.scm)} SwiftCodeMetrics records, {len(join.records)} SwiftStats records, "
                   f"{len(join.joined)} joined; skipped (no SwiftStats kind): "
                   + (", ".join(f"{k} {v}" for k, v in sorted(join.skipped.items())) or "none"))
    verdict.listing(join.scm_duplicates + join.record_duplicates)

    differences = []
    for key, scm in sorted(join.joined.items()):
        record = join.by_key[key]
        expected_module = join.module_of_target.get(record["module"])
        if scm["key"]["module"] != expected_module:
            differences.append(f"{key}: SwiftCodeMetrics was given module {scm['key']['module']!r}, "
                               f"the record's target {record['module']!r} has C99 name {expected_module!r}")
        theirs = record.get("complexity") or {}
        for field in ("cognitive", "decisionCount", "maxNesting", "swiftLintCompatible", "hasSyntaxErrors"):
            if field in theirs and theirs[field] != scm["complexity"][field]:
                differences.append(f"{key}: complexity.{field} scan {theirs[field]}, probe {scm['complexity'][field]}")
        if not theirs:
            differences.append(f"{key}: joined, but the scan has no complexity block")
    verdict.result("joined records: C99 module in, the scan's complexity equals the probe's", not differences,
                   f"{len(join.joined)} records compared" if not differences else "")
    verdict.listing(differences)


# --------------------------------------------------------------------------
# Expected coupling (design 2.1-2.2)


def fan_out_block(fan_out):
    by_receiver = fan_out.get("byReceiver") or {}
    unknown = sorted(set(by_receiver) - {raw for raw, _ in RECEIVERS})
    return {
        "headline": fan_out["fanOut"],
        "implicitMember": fan_out["fanOutImplicitMember"],
        "chained": fan_out["fanOutChained"],
        "distinctBaseNames": fan_out["distinctBaseNames"],
        "macroExpansions": fan_out["macroExpansionCount"],
        # A missing key is 0: SwiftCodeMetrics omits zero counts.
        "byReceiver": {name: by_receiver.get(raw, 0) for raw, name in RECEIVERS},
    }, unknown


def parameters_block(parameters):
    return {name: parameters[field] for name, field in PARAMETERS}


def common_block(common):
    return {name: sorted(common[name], key=nfc_order) for name in COMMON}


class Expectation:
    """Every record's expected `coupling` (None for none), why, and the
    warnings the rules imply."""

    def __init__(self, join):
        self.join = join
        self.coupling = {}
        self.reason = {}          # key -> rule that decided it, for the tally
        self.warnings = []        # expected messages, by rule
        self.unknown_receivers = []
        self.unplaced_accessor_parameters = []
        for record in join.records:
            key = record["key"]
            scm = join.joined.get(key)
            if scm is not None:
                self.coupling[key], self.reason[key] = self.joined(record, scm)
            elif record["kind"] == "subscript" and join.accessors_of.get(key):
                self.coupling[key], self.reason[key] = self.placed(record, join)
            else:
                self.coupling[key], self.reason[key] = None, f"no SwiftCodeMetrics record ({record['kind']})"
        self.join_warnings(join)

    def joined(self, record, scm):
        status = scm["couplingStatus"]
        if status == "needs_module_pass":
            self.warnings.append(f"SwiftCodeMetrics left {record['key']} at needs_module_pass after the module pass")
            return None, "needs_module_pass"
        if status not in STATUSES:
            # Reading: section 1.5's warning; the noun for a status isn't given.
            self.warnings.append(f"unknown SwiftCodeMetrics coupling status \"{status}\"")
            return None, f"unknown status {status}"
        stored = STATUSES[status]
        block = {"status": stored, "fanOut": None, "parameters": None, "common": None}
        if stored == "computed" and scm.get("fanOut") is not None:
            block["fanOut"], unknown = fan_out_block(scm["fanOut"])
            if unknown:
                self.unknown_receivers.append(f"{record['key']}: receiver kinds {unknown}")
        if scm.get("parameters") is not None:
            if record["kind"] == "accessor":
                # Design 2.2: an accessor's parameter extras are null (they
                # go to its subscript); SwiftStats gives accessors no count.
                if not self.is_placement_accessor(record):
                    self.unplaced_accessor_parameters.append(record["key"])
            else:
                block["parameters"] = parameters_block(scm["parameters"])
        if scm.get("commonCoupling") is not None:
            block["common"] = common_block(scm["commonCoupling"])
        return block, f"joined, {stored}"

    def is_placement_accessor(self, record):
        return self.join.by_key.get(record.get("parentKey"), {}).get("kind") == "subscript"

    def placed(self, subscript, join):
        """Design 2.2: a subscript with explicit accessors takes the extras
        of its first accessor, in source order, whose SwiftCodeMetrics
        record has parameters; its status is `throughAccessors`, its fan-out
        and common coupling stay null."""
        accessors = sorted(join.accessors_of[subscript["key"]],
                           key=lambda r: (r["range"]["start"]["line"], r["range"]["start"]["column"]))
        for accessor in accessors:
            scm = join.joined.get(accessor["key"])
            if scm is not None and scm.get("parameters") is not None:
                return {"status": "throughAccessors", "fanOut": None,
                        "parameters": parameters_block(scm["parameters"]), "common": None}, "placed, throughAccessors"
        # Reading: no accessor has parameters, so nothing places; no coupling.
        return None, "subscript whose accessors carry no parameters"

    def join_warnings(self, join):
        """Design 3.1's two join warnings, texts kept from M7's join."""
        for record in join.records:
            if record["key"] in join.joined:
                continue
            # Reading: "a subscript scored through its accessors" is a
            # subscript record some accessor record names as its parent.
            if record["kind"] == "subscript" and join.accessors_of.get(record["key"]):
                continue
            self.warnings.append(f"no complexity score for {record['key']}")
        for scm in join.unjoined_scm:
            self.warnings.append(f"complexity of {scm['name']} at line {scm['lines']['startLine']} "
                                 "(inside a macro's arguments?) joins no record")


# Design 2.1's JSON leaves of `coupling`, in the table's order.
LEAVES = (
    ["status",
     "fanOut.headline", "fanOut.implicitMember", "fanOut.chained", "fanOut.distinctBaseNames",
     "fanOut.macroExpansions"]
    + ["fanOut.byReceiver." + name for _, name in RECEIVERS]
    + ["parameters." + name for name, _ in PARAMETERS]
    + ["common." + name for name in COMMON]
)


def leaf(block, path):
    """The value at a dotted path; None when the path or a group on it is
    null or absent (an absent group reads as null)."""
    value = block
    for part in path.split("."):
        if not isinstance(value, dict):
            return None
        value = value.get(part)
    return value


def extra_paths(block, prefix=""):
    """Leaf paths of the scan's block that design 2.1 doesn't name."""
    extra = []
    for name, value in block.items():
        path = prefix + name
        if isinstance(value, dict):
            extra += extra_paths(value, path + ".")
        elif path not in LEAVES and not any(known.startswith(path + ".") for known in LEAVES):
            extra.append(path)
    return extra


def check_coupling(verdict, join, expectation):
    verdict.section("every record's coupling block (design 2.1-2.2)")
    differences = []
    compared = Counter()
    for record in join.records:
        key = record["key"]
        mine = expectation.coupling[key]
        theirs = record.get("coupling")
        compared["with coupling" if mine is not None else "without"] += 1
        if mine is None or theirs is None:
            if (mine is None) != (theirs is None):
                differences.append(f"{key}: scan {'has a coupling block' if theirs is not None else 'has none'}, "
                                   f"mine {'has one' if mine is not None else 'has none'} ({expectation.reason[key]})")
            continue
        for path in LEAVES:
            if leaf(theirs, path) != leaf(mine, path):
                differences.append(f"{key}: {path} scan {leaf(theirs, path)!r}, mine {leaf(mine, path)!r}")
        differences += [f"{key}: {path} in the scan's block, not in design 2.1" for path in extra_paths(theirs)]
    verdict.result("records[].coupling equals the re-derived block", not differences,
                   f"{compared['with coupling']} with a block, {compared['without']} without"
                   + (f"; {len(differences)} differences" if differences else ""))
    verdict.listing(differences)
    verdict.result("SwiftCodeMetrics gave no receiver kind the design doesn't name",
                   not expectation.unknown_receivers, "")
    verdict.listing(expectation.unknown_receivers)
    if expectation.unplaced_accessor_parameters:
        verdict.info(f"note: {len(expectation.unplaced_accessor_parameters)} accessor records whose parent isn't a "
                     "subscript record carry SwiftCodeMetrics parameters (nulled by design 2.2's accessor rule)")
        verdict.listing(expectation.unplaced_accessor_parameters)


def check_warnings(verdict, scan, expectation):
    verdict.section("the function join's warnings (design 3.1, 2.1)")
    patterns = ("no complexity score for ", "complexity of ", "SwiftCodeMetrics left ",
                "unknown SwiftCodeMetrics coupling status ")
    theirs = Counter(w["message"] for w in scan.get("warnings", [])
                     if w["message"].startswith(patterns))
    mine = Counter(expectation.warnings)
    differences = [f"scan x{theirs[m]}, mine x{mine[m]}: {m}" for m in sorted(set(theirs) | set(mine))
                   if theirs[m] != mine[m]]
    verdict.result("the scan's join warnings are exactly the rules'", not differences,
                   f"{sum(mine.values())} expected" if not differences else "")
    verdict.listing(differences)


def tally(verdict, join, expectation):
    verdict.section("tally by rule (design 10.4 step 3: values present except where 2.1's nil rules say)")
    reasons = Counter(expectation.reason.values())
    for reason, count in sorted(reasons.items()):
        verdict.info(f"{count:>7}  {reason}")
    groups = Counter()
    for key, block in expectation.coupling.items():
        if block is None:
            continue
        for group in ("fanOut", "parameters", "common"):
            if block[group] is None:
                kind = join.by_key[key]["kind"]
                groups[f"{group} null ({block['status']}, {kind})"] += 1
    for reason, count in sorted(groups.items()):
        verdict.info(f"{count:>7}  {reason}")


# --------------------------------------------------------------------------
# The store (design 7.1; columns exist from step 5)


def store_value(block, path):
    """The value design 7.1's column holds, for the JSON leaf `path` (or a
    list's length, `#`, or the whole `common` group as JSON)."""
    if block is None:
        return None
    if path == "common":
        common = block.get("common")
        return None if common is None else {name: common[name] for name in COMMON}
    if path.endswith("#"):
        names = leaf(block, path[:-1])
        return None if names is None else len(names)
    return leaf(block, path)


def check_store(verdict, scan, expectation, args):
    verdict.section("the v7 function columns (design 7.1)")
    try:
        database = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
    except sqlite3.Error as error:
        fail(f"the store {args.store} doesn't open: {error}")
    columns = {row[1] for row in database.execute("PRAGMA table_info(function)")}
    missing = [name for name, _ in STORE_COLUMNS if name not in columns]
    verdict.result("the function table has the 25 v7 columns", not missing, ", ".join(missing))
    if missing:
        return
    snapshot = args.snapshot
    if snapshot is None:
        row = database.execute("SELECT max(id) FROM snapshot WHERE package = ?", (scan["package"],)).fetchone()
        snapshot = row[0] if row else None
    if snapshot is None:
        verdict.result("a snapshot of the scan's package is stored", False, scan["package"])
        return
    names = [name for name, _ in STORE_COLUMNS]
    rows = {row[0]: row[1:] for row in database.execute(
        f"SELECT key, {', '.join(names)} FROM function WHERE snapshotId = ?", (snapshot,))}
    differences = []
    for key, block in expectation.coupling.items():
        if key not in rows:
            differences.append(f"{key}: no function row")
            continue
        for (name, path), stored in zip(STORE_COLUMNS, rows[key]):
            mine = store_value(block, path)
            if name == "commonCouplingNames" and stored is not None:
                try:
                    stored = json.loads(stored)
                except ValueError:
                    differences.append(f"{key}: commonCouplingNames isn't JSON: {stored!r}")
                    continue
            if stored != mine:
                differences.append(f"{key}: {name} store {stored!r}, mine {mine!r}")
    differences += [f"{key}: a function row the scan JSON doesn't list" for key in sorted(set(rows) - set(expectation.coupling))]
    verdict.result(f"snapshot {snapshot}: the 25 columns of every row equal the re-derived values", not differences,
                   f"{len(rows)} rows" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)


# --------------------------------------------------------------------------
# Modes


def mode_syntax(args):
    scan = read_json(args.scan, "scan JSON")
    probe = run_probe(args, scan)
    verdict = Verdict(args.all)
    print(f"coupling-check syntax: {scan.get('package')} ({len(scan.get('records', []))} records), "
          f"probe over {args.clone}")
    check_inputs(verdict, scan, probe)
    join = Join(scan, probe)
    check_join(verdict, join)
    expectation = Expectation(join)
    check_coupling(verdict, join, expectation)
    check_warnings(verdict, scan, expectation)
    if args.store:
        check_store(verdict, scan, expectation, args)
    tally(verdict, join, expectation)
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: syntax (function part)")
    return 1 if verdict.failed else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    modes = parser.add_subparsers(dest="mode", required=True)
    syntax = modes.add_parser("syntax", help="re-derive the syntax values (step 3: the function part)")
    syntax.add_argument("clone", help="the scanned package's root")
    syntax.add_argument("scan", help="the scan JSON (`scan --format json`)")
    syntax.add_argument("--probe", help="the coupling-probe binary, run in place beside its bundle")
    syntax.add_argument("--probe-json", help="a probe output to read instead of running the probe")
    syntax.add_argument("--keep-probe-json", help="also write the probe's output here")
    syntax.add_argument("--table", help="a PlatformTable.json for the probe (default: its bundle)")
    syntax.add_argument("--store", help="the store the scan saved into (v7 columns, from step 5)")
    syntax.add_argument("--snapshot", type=int, help="the snapshot id (default: the package's latest)")
    syntax.add_argument("--all", action="store_true", help="list every difference")
    for later, step in (("rows", "5"), ("edges", "6b"), ("crosscheck", "7"), ("diff", "8a")):
        modes.add_parser(later, help=f"written in plan step {step}")
    args = parser.parse_args()
    if args.mode != "syntax":
        fail(f"mode {args.mode} is written in a later plan step")
    sys.exit(mode_syntax(args))


if __name__ == "__main__":
    main()
