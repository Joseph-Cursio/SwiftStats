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
         [--snapshot <id>] [--probe-json <file>] [--table <file>]
         [--write-expected <file>] [--all]
      Runs the probe on <clone> and checks that the probe's own describe
      gives the scan JSON's targets and files (T14). Then:
      - Step 3, the function part: joins the probe's records to the scan's
        by (file, line, column + 3 on line 1 of a file with a byte order
        mark, kind) (design 3.1) and re-derives every record's `coupling`
        block from section 2.1-2.2's words (status, fan-out and its
        receiver split, the five parameter extras with subscript
        placement, the common-coupling lists), with section 3.1's join
        warnings and 2.1's `needs_module_pass` warning.
      - Step 4, the rest: joins SwiftCodeMetrics' types to the scan's type
        records (3.2-3.4: expected paths, extension facts by position,
        local types through their function), makes the identities (3.6,
        with `typeFile` from the probe's own file-scope facts), the
        per-type values (2.3), the stored edges with reference
        attribution, `aliasOnly` and first positions (2.4, 3.9), the
        cycles and their numbering (2.4), the import pairs and unresolved
        extensions (2.5) and the module values (2.5, 8.3), and compares
        them with `syntaxCoupling`, the module-scope roll-ups and section
        3.7's warnings.
      With --store (from step 5), the 25 v7 `function` columns, the four
      syntax tables and the `coupling.module.*` roll-up metrics of the
      snapshot must hold the same values. --write-expected writes the
      re-derived values as JSON, for reading beside the scan's.
  rows <scan.json> --store <store> [--snapshot <id>] [--all]
      Step 5 (design 7.1-7.5, 4, 8.3, and 5.4's two index tables from step
      6b): the v7 rows of the snapshot the scan saved equal the scan JSON.
      Checks the v7 schema (user_version 7, migration v7, the six tables'
      columns, NULLs, keys, indexes and cascade, the 25 `function`
      columns); presence (`syntaxCoupling` exactly when
      `metrics.couplingDefinition` is set, no syntax rows otherwise, the
      `coupling platform table:` option); that the stored report blob holds
      the scan JSON's coupling parts; every record's 25 columns against its
      `coupling` block; `syntaxType`, `syntaxTypeEdge`, the cycles rebuilt
      from `syntaxType.cycle`, `syntaxModuleEdge` and
      `syntaxUnresolvedExtension` against `syntaxCoupling`; the
      `coupling.*` roll-up metrics against `rollups[].coupling`; and
      `typeEdge` and `indexSystemModule` against `index.typeEdges` and
      `.systemModules` (absent, with no rows, while the index run's
      options hold no `edges:` rule). Also each stored row's own
      well-formedness (enum values, sorted JSON lists, a mask without
      reserved bits). It trusts only the scan JSON and the store, and runs
      no tool.
  edges <clone> <scan.json> --probe <binary> [--store <store>]
        [--snapshot <id>] [--describe <file>] [--library <dylib>]
        [--index-store <dir>] [--reader <dump.json> --root-spelling <token>
        --build-spelling <token>] [--sites-json <file>]
        [--keep-sites-json <file>] [--write-rows <file>] [--own-only] [--all]
      Step 6b (design 5.1-5.5, with 5.3's errata E6 and E7): re-derives
      every `typeEdge` row (USRs, identities, mask, first reference) and
      every `indexSystemModule` row from the index store of <clone>'s T1
      build (`.swiftstats/index-build/out`), read by Scripts/index-check.py's
      own ctypes reader and its reimplementation of M7's reference graph
      (u7), which is loaded from beside this script. The site bits come
      from the probe's `sites` mode at the positions of the explicit type
      mentions. Compares them with the scan JSON's `index.typeEdges` and
      `.systemModules` and, with --store, the snapshot's rows; checks the
      `edges:` option (5.5's text verbatim, right after `types:`) and the
      lists' presence by it; checks 5.1's per-USR invariants (referrer
      counts and cycles from the rows) against `index.types`, for both my
      rows and the scan's; and checks that no type mention went unfound
      and that the scan's not-found warning agrees. --own-only re-derives
      and checks the invariants without comparing rows with a scan that has
      none (a build before step 6b). --write-rows writes the re-derived
      rows as JSON.
  crosscheck, diff
      Written in steps 7 and 8a.

Inputs the syntax mode trusts (T7): from the scan JSON, each function record's
file, range, kind, key, parentKey and module; each type record's name,
kind, module, file, range and isLocal; the targets' names and file lists
(checked against the probe's own describe); `configuration`'s exclusions
(which must be empty: the probe applies none) and
`metrics.swiftLintIgnoresCaseStatements` (passed to the probe as the one
MetricsOptions setting a scan takes from `.swiftlint.yml`, design 1.3).
Nothing else: every coupling value, every file assignment of a
SwiftCodeMetrics record, every byte order mark and every file-scope fact
comes from the probe or from the clone's own bytes. No file-scope fact
from SwiftStats is used (records' `typeFile` is never read).

Readings of the design this mode makes where its words leave a choice are
listed in the step notes (`m7b-notes/m7b-03-checker.md` for the function
part, `m7b-notes/m7b-04-checker.md` for the rest,
`m7b-notes/m7b-05-checker.md` for the rows mode,
`m7b-notes/m7b-06b-checker.md` for the edges mode and the probe's `sites`
mode) and marked "Reading" below. The edges mode's inputs are listed at the
head of its section.

Exit status: 0 when every check passes, 1 when one fails, 2 on bad input
(arguments, a probe that doesn't run, JSON that doesn't read).
"""

import argparse
import bisect
import json
import os
import re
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


def open_store(verdict, scan, args):
    """The store, read only, and the snapshot to compare (reading 9)."""
    try:
        database = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
    except sqlite3.Error as error:
        fail(f"the store {args.store} doesn't open: {error}")
    snapshot = args.snapshot
    if snapshot is None:
        row = database.execute("SELECT max(id) FROM snapshot WHERE package = ?", (scan["package"],)).fetchone()
        snapshot = row[0] if row else None
    if snapshot is None:
        verdict.section("the store")
        verdict.result("a snapshot of the scan's package is stored", False, scan["package"])
    return database, snapshot


def check_store(verdict, expectation, database, snapshot):
    verdict.section("the v7 function columns (design 7.1)")
    columns = {row[1] for row in database.execute("PRAGMA table_info(function)")}
    missing = [name for name, _ in STORE_COLUMNS if name not in columns]
    verdict.result("the function table has the 25 v7 columns", not missing, ", ".join(missing))
    if missing:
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
# Step 4: sources as tree byte offsets (design 3.9)


class SourceText:
    """One file's bytes as SwiftSyntax's tree holds them: a UTF-8 byte
    order mark taken off (design 3.9), lines split at LF, CRLF or CR, as
    SourceLocationConverter splits them."""

    LINE_BREAK = re.compile(rb"\r\n|\r|\n")

    def __init__(self, data):
        self.bom = data.startswith(b"\xef\xbb\xbf")
        self.body = data[BYTE_ORDER_MARK_LENGTH:] if self.bom else data
        self.starts = [0] + [match.end() for match in self.LINE_BREAK.finditer(self.body)]

    def offset(self, line, column):
        """A SwiftStats (line, column) as a tree offset: the mark's 3 bytes
        come off the column on line 1 (design 3.9)."""
        if line == 1 and self.bom:
            column -= BYTE_ORDER_MARK_LENGTH
        return self.starts[line - 1] + column - 1

    def end_offset(self, line, column):
        """A SwiftStats range end, which names its last character, as the
        exclusive tree offset after that character."""
        start = self.offset(line, column)
        if start >= len(self.body):
            return start
        lead = self.body[start]
        width = 1 if lead < 0x80 else 2 if lead < 0xE0 else 3 if lead < 0xF0 else 4
        return start + width

    def line_of(self, offset):
        return bisect.bisect_right(self.starts, offset)


class Sources:
    """The clone's files, read once each."""

    def __init__(self, clone):
        self.clone = clone
        self.texts = {}

    def text(self, path):
        if path not in self.texts:
            try:
                with open(os.path.join(self.clone, path), "rb") as handle:
                    self.texts[path] = SourceText(handle.read())
            except OSError:
                self.texts[path] = None
        return self.texts[path]


# --------------------------------------------------------------------------
# Step 4: the syntax types, edges, cycles, import pairs and module values
# (design 2.3-2.5, 3.2-3.9)

# Design 3.6: the identity's parts, in the identity order's list order.
IDENTITY_FIELDS = ["module", "typePath", "typeFile", "kindClass", "localTo"]
# Design 2.3 / 7.1: syntaxType's value columns, which are also the JSON keys
# (reading 16 in the step-4 notes).
TYPE_COLUMNS = [
    "kind", "isTest", "file", "line",
    "nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties", "subscripts", "noa", "caseCount",
    "wmcCognitive", "wmcDecisions", "wmcIsDefaults", "lcom4", "lcom4NullReason",
    "ceTotal", "ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs",
    "externalNameCount", "platformNameCount", "caWithinModule",
    "unresolvedTypeRefs", "ambiguousTypeRefs", "hasKnownAttachedMacro", "cycle",
]
SIZE_COLUMNS = ["nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties", "subscripts", "noa"]
COUPLING_COLUMNS = ["ceTotal", "ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs",
                    "externalNameCount", "platformNameCount", "caWithinModule"]
# Design 2.4 / 7.1: syntaxTypeEdge's value columns.
EDGE_COLUMNS = ["kinds", "targetClass", "weakOrUnowned", "references", "aliasOnly", "file", "line"]
# Design 2.5 / 7.1: syntaxModuleEdge's value columns.
MODULE_EDGE_COLUMNS = ["facts", "conditionalFacts", "exportedFacts", "conditions", "files"]
UNRESOLVED_COLUMNS = ["module", "extendedType", "file", "line"]
# Design 2.5 / 8.3: the module group of a module-scope roll-up.
MODULE_VALUES = ["ceAll", "cePackage", "ceWithReexports", "caDirect", "caWithReexports", "caTests", "instability",
                 "importPairs"]
BOOLEAN_COLUMNS = {"isTest", "wmcIsDefaults", "hasKnownAttachedMacro", "weakOrUnowned", "aliasOnly"}
JSON_COLUMNS = {"unresolvedTypeRefs", "ambiguousTypeRefs", "kinds", "conditions"}
# Design 1.5: the raw values each mapping knows.
TYPE_KINDS = {"class", "enum", "protocol", "struct", "actor", "extension_group"}
EDGE_KINDS = {"body", "case_payload", "conformance", "constraint", "inheritance", "refinement", "signature",
              "stored_property", "typealias", "wrapper"}
TARGET_CLASSES = {"concrete", "protocol", "view", "namespace"}
NULL_REASONS = ["not_applicable_kind", "no_stored_properties", "fewer_than_two_members", "no_state_use"]


def key_tuple(key):
    """A SwiftCodeMetrics TypeKey as a hashable value."""
    local = key.get("localTo")
    return (key["module"], tuple(key["path"]), key.get("file"),
            None if local is None else (local["module"], local["text"], local.get("file")))


def key_description(key):
    """TypeKey.description, as SwiftCodeMetrics spells it."""
    text = ".".join([key["module"]] + key["path"])
    local = key.get("localTo")
    if local is not None:
        text += f" in {local['module']}::{local['text']}" + (f" @ {local['file']}" if local.get("file") else "")
    if key.get("file"):
        text += f" @ {key['file']}"
    return text


def identity_json(identity):
    return dict(zip(IDENTITY_FIELDS, identity))


def identity_text(identity):
    module, path, type_file, kind_class, local_to = identity
    return f"{module}.{path}" + (f" @ {type_file}" if type_file else "") + \
        (" (extension group)" if kind_class == "extensionGroup" else "") + (f" local to {local_to}" if local_to else "")


class TypeRecord:
    """One SwiftStats type record of the scan JSON, with its range as tree
    byte offsets."""

    def __init__(self, index, record, sources):
        self.index = index
        self.record = record
        self.name = record["name"]
        self.kind = record["kind"]
        self.module = record["module"]
        self.file = nfc(record["file"])
        self.is_local = bool(record.get("isLocal"))
        start, end = record["range"]["start"], record["range"]["end"]
        self.start = (start["line"], start["column"])
        self.end = (end["line"], end["column"])
        text = sources.text(self.file)
        self.text = text
        self.start_offset = text.offset(*self.start) if text else None
        self.end_offset = text.end_offset(*self.end) if text else None

    def contains(self, other):
        return self.start_offset <= other.start_offset and other.end_offset <= self.end_offset

    def order(self):
        """Design 3.2's primary order: file in code point order, start."""
        return (self.file, self.start)


class Fact:
    """One SwiftCodeMetrics ExtensionFact, with the result that holds it
    (None for an unresolved extension)."""

    def __init__(self, module, holder, fact):
        self.module = module
        self.holder = holder
        self.fact = fact
        self.file = nfc(fact["file"])
        self.start = fact["range"]["start"]
        self.end = fact["range"]["end"]
        self.record = None


class Result:
    """One SwiftCodeMetrics TypeResult and what the joins make of it."""

    def __init__(self, module, number, result):
        self.module = module          # the probe's module entry
        self.number = number          # its index in the module's types
        self.result = result
        self.key = result["key"]
        self.kind = result["kind"]
        self.path = ".".join(self.key["path"])
        self.is_group = self.kind == "extension_group"
        self.records = []             # joined SwiftStats records (nominal)
        self.facts = []               # its ExtensionFacts
        self.local_to = ""
        self.area = None              # (file, start, end) a local type lies in
        self.primary = None
        self.identity = None          # set when stored


class TypeModel:
    """Every syntax value of design 2.3-2.5, re-derived from the probe's
    SwiftCodeMetrics results and the scan's type and function records."""

    def __init__(self, scan, probe, join, sources):
        self.sources = sources
        self.undecided = []           # cases the design's words don't decide
        self.notes = []
        self.warnings = []            # expected section 3.7 warnings: (prefix, suffix)
        self.tallies = Counter()
        self.module_names(probe)
        self.read_records(scan, probe)
        self.read_results(probe)
        self.join_extensions()
        self.local_functions(probe, join)
        self.join_nominals()
        self.make_identities()
        self.make_values()
        self.make_edges()
        self.attribute(probe)
        self.make_cycles()
        self.make_imports(probe)
        self.make_module_values(probe)
        self.check_raw_values()

    # -- names (design 1.2)

    def module_names(self, probe):
        targets_of = defaultdict(list)
        for module in probe["modules"]:
            targets_of[module["module"]].append(module["target"])
        self.target_of_c99 = {}
        for c99, targets in targets_of.items():
            targets = sorted(targets)
            self.target_of_c99[c99] = targets[0]
            for other in targets[1:]:
                self.exact(f"targets {targets[0]} and {other} share the C99 name {c99}; coupling uses {targets[0]}")
        self.is_test = {module["target"]: module["isTest"] for module in probe["modules"]}

    def target(self, name):
        return self.target_of_c99.get(name, name)

    def exact(self, message):
        self.warnings.append((message, None))

    def masked(self, prefix, suffix):
        self.warnings.append((prefix, suffix))

    # -- inputs

    def read_records(self, scan, probe):
        self.records = [TypeRecord(index, record, self.sources) for index, record in enumerate(scan.get("types", []))]
        unread = sorted({record.file for record in self.records if record.text is None})
        self.undecided += [f"{path}: a type record's file doesn't read in the clone" for path in unread]
        self.records = [record for record in self.records if record.text is not None]
        self.records_in = defaultdict(list)
        for record in self.records:
            self.records_in[record.file].append(record)
        # The probe's file-scope facts (T7), by (file, line, column) in the
        # tree's columns; the scan's column carries the mark's 3 bytes.
        self.declarations = {}
        for module in probe["modules"]:
            for source in module["files"]:
                text = self.sources.text(source["path"])
                if text is not None and text.bom != source["byteOrderMark"]:
                    self.undecided.append(f"{source['path']}: the probe and the checker disagree on a byte order mark")
                for declaration in source["typeDeclarations"]:
                    self.declarations[(source["path"], declaration["line"], declaration["column"])] = declaration
        self.file_scoped = {}
        for record in self.records:
            if record.kind == "extension":
                continue
            line, column = record.start
            if line == 1 and record.text.bom:
                column -= BYTE_ORDER_MARK_LENGTH
            declaration = self.declarations.get((record.file, line, column))
            if declaration is None:
                self.undecided.append(f"type record {record.module}.{record.name} at {record.file}:{line}: "
                                      "the probe lists no type declaration there, so its file scope is unknown")
                self.file_scoped[record.index] = False
                continue
            if declaration["isLocal"] != record.is_local:
                self.notes.append(f"{record.module}.{record.name} at {record.file}:{line}: isLocal scan "
                                  f"{record.is_local}, probe {declaration['isLocal']}")
            self.file_scoped[record.index] = (not record.is_local) and declaration["fileScoped"]
            self.tallies["file-scoped by another reading" if self.other_file_scope(declaration, record)
                         != self.file_scoped[record.index] else "file scope: readings agree"] += 1

    def other_file_scope(self, declaration, record):
        """The reading that also counts an extension of a file-scoped type of
        the same file (reading 14b): information only."""
        if record.is_local:
            return False
        if declaration["fileScoped"]:
            return True
        for component in declaration["components"][:-1]:
            if component["kind"] != "extension":
                continue
            for other in self.records_in[record.file]:
                if other.kind != "extension" and not other.is_local and other.name == component["name"] \
                        and self.declared_file_scoped(other):
                    return True
        return False

    def declared_file_scoped(self, record):
        line, column = record.start
        if line == 1 and record.text.bom:
            column -= BYTE_ORDER_MARK_LENGTH
        declaration = self.declarations.get((record.file, line, column))
        return bool(declaration and declaration["fileScoped"])

    def read_results(self, probe):
        self.results = []
        self.facts = []
        self.modules = {module["target"]: module for module in probe["modules"]}
        for module in probe["modules"]:
            for number, result in enumerate(module["types"]):
                entry = Result(module, number, result)
                self.results.append(entry)
                for fact in result["extensions"]:
                    entry.facts.append(Fact(module, entry, fact))
                self.facts += entry.facts
            self.facts += [Fact(module, None, fact) for fact in module["unresolvedExtensions"]]

    # -- extensions (design 3.3)

    def join_extensions(self):
        self.fact_of = {}             # extension record index -> Fact
        for fact in self.facts:
            candidates = [record for record in self.records_in[fact.file] if record.kind == "extension"]
            exact = [record for record in candidates if record.start_offset == fact.start]
            if len(exact) > 1:
                self.undecided.append(f"{fact.file}: {len(exact)} extension records start at offset {fact.start}")
            if exact:
                fact.record = exact[0]
                self.tallies["extension facts joined by start"] += 1
                if exact[0].end_offset != fact.end:
                    self.tallies["extension facts whose end differs from the record's"] += 1
            else:
                holding = [record for record in candidates
                           if record.start_offset <= fact.start < record.end_offset]
                if holding:
                    fact.record = max(holding, key=lambda record: (record.start_offset, -record.end_offset))
                    self.tallies["extension facts joined by containment"] += 1
            if fact.record is None:
                text = self.sources.text(fact.file)
                line = text.line_of(fact.start) if text else "?"
                self.exact(f"SwiftCodeMetrics extension of {fact.fact['extendedType']} at {fact.file}:{line} "
                           "joins no extension record")
                continue
            if fact.record.index in self.fact_of:
                self.undecided.append(f"extension record {fact.record.name} at {fact.record.file}:"
                                      f"{fact.record.start[0]}: two SwiftCodeMetrics extension facts join it")
                continue
            self.fact_of[fact.record.index] = fact
        for record in self.records:
            if record.kind == "extension" and record.index not in self.fact_of:
                self.exact(f"extension of {record.name} at {record.file}:{record.start[0]} "
                           "joins no SwiftCodeMetrics extension")

    # -- local types' functions (design 3.4)

    def local_functions(self, probe, join):
        self.scm_function = {}
        for module in probe["modules"]:
            for function in module["functions"]:
                key = function["key"]
                self.scm_function[(key["module"], key["text"], key.get("file"))] = (module["target"], function)
        self.swiftstats_of = {}
        for key, scm in join.joined.items():
            self.swiftstats_of[(scm["target"], scm["index"])] = join.by_key[key]
        self.function_areas = defaultdict(list)
        for record in join.records:
            area = self.record_area(record)
            if area is not None:
                self.function_areas[area[0]].append(area[1:])

    def in_no_function(self, record):
        return not any(start <= record.start_offset and record.end_offset <= end
                       for start, end in self.function_areas[record.file])

    def record_area(self, record):
        """A SwiftStats function record's (file, start, end) in tree offsets."""
        text = self.sources.text(nfc(record["file"]))
        if text is None:
            return None
        start, end = record["range"]["start"], record["range"]["end"]
        return (nfc(record["file"]), text.offset(start["line"], start["column"]),
                text.end_offset(end["line"], end["column"]))

    # -- nominal types (design 3.2, 3.4)

    def expected_path(self, record):
        """Design 3.2's expected SwiftCodeMetrics path of a non-local record."""
        enclosing = [other for other in self.records_in[record.file]
                     if other.kind == "extension" and other is not record and other.contains(record)]
        if not enclosing:
            return record.name
        outermost = min(enclosing, key=lambda other: (other.start_offset, -other.end_offset))
        fact = self.fact_of.get(outermost.index)
        prefix = outermost.name + "."
        if fact is None or fact.holder is None:
            self.undecided.append(f"type record {record.module}.{record.name} at {record.file}:{record.start[0]}: "
                                  "its extension joins no extension of a SwiftCodeMetrics type, so design 3.2 "
                                  "gives it no expected path (its name is used)")
            return record.name
        if not record.name.startswith(prefix):
            self.undecided.append(f"type record {record.module}.{record.name}: its name doesn't start with its "
                                  f"extension's rendered name {outermost.name!r} (its name is used)")
            return record.name
        return fact.holder.path + "." + record.name[len(prefix):]

    def join_nominals(self):
        nominal = [record for record in self.records if record.kind != "extension"]
        by_expected = defaultdict(list)
        by_local_name = defaultdict(list)
        for record in nominal:
            if record.is_local:
                by_local_name[(record.module, record.name)].append(record)
            else:
                by_expected[(record.module, self.expected_path(record))].append(record)
        claims = defaultdict(list)
        for entry in self.results:
            if entry.is_group:
                continue
            target = self.target(entry.key["module"])
            if entry.key.get("localTo") is None:
                for record in by_expected[(target, entry.path)]:
                    if entry.key.get("file") is None or record.file == entry.key["file"]:
                        claims[record.index].append(entry)
                continue
            self.resolve_local(entry)
            if entry.area is None:
                # Reading 18b: no SwiftCodeMetrics record has the localTo key
                # (its `<context>` key of a property initialiser), so the type
                # joins the module's local records of its path that lie in no
                # SwiftStats function record.
                for record in by_local_name[(target, entry.path)]:
                    if (entry.key.get("file") is None or record.file == entry.key["file"]) \
                            and self.in_no_function(record):
                        claims[record.index].append(entry)
                continue
            area_file, area_start, area_end = entry.area
            for record in by_local_name[(target, entry.path)]:
                if record.file == area_file and area_start <= record.start_offset and record.end_offset <= area_end:
                    claims[record.index].append(entry)
        by_index = {record.index: record for record in nominal}
        for index, entries in claims.items():
            chosen = entries[0]
            if len(entries) > 1:
                chosen = self.choose(by_index[index], entries)
            if chosen is not None:
                chosen.records.append(by_index[index])
        for entry in self.results:
            if entry.is_group:
                continue
            if not entry.records:
                local = f" local to {entry.local_to}" if entry.key.get("localTo") is not None else ""
                # Reading 19: the file in this text is masked.
                self.masked(f"SwiftCodeMetrics type {self.target(entry.key['module'])}.{entry.path}{local} in ",
                            " joins no type record (inside a macro's arguments?)")
                self.tallies["SwiftCodeMetrics types that join no record"] += 1
                continue
            entry.records.sort(key=TypeRecord.order)
            entry.primary = entry.records[0]
            self.tallies["type records joined as variants"] += len(entry.records) - 1
            if entry.primary.kind != entry.kind:
                self.exact(f"SwiftCodeMetrics reads {self.target(entry.key['module'])}.{entry.path} as {entry.kind} "
                           f"and SwiftStats as {entry.primary.kind}")
        joined = {record.index for entry in self.results for record in entry.records}
        for record in nominal:
            if record.index not in joined:
                # Reading 20: <path> is the record's own name.
                self.exact(f"type {record.module}.{record.name} in {record.file} has no SwiftCodeMetrics type")

    def resolve_local(self, entry):
        local = entry.key["localTo"]
        found = self.scm_function.get((local["module"], local["text"], local.get("file")))
        record = self.swiftstats_of.get((found[0], found[1]["index"])) if found else None
        if record is not None:
            entry.local_to = record["key"]
            entry.area = self.record_area(record)
            return
        entry.local_to = f"{self.target(local['module'])}::{local['text']}" + \
            (f" @ {local['file']}" if local.get("file") else "")
        # Reading 18c: the file in this text is masked.
        self.masked(f"local type {entry.path} in ",
                    ": its enclosing function joins no record, so its identity uses SwiftCodeMetrics' key")
        if found:
            # Reading 18: the local type then lies in the SwiftCodeMetrics
            # record's own byte range.
            entry.area = (nfc(found[1]["file"]), found[1]["range"]["start"], found[1]["range"]["end"])
        self.tallies["local types whose function joins no record"] += 1

    def choose(self, record, entries):
        """Reading 17: one record, several results."""
        if not record.is_local:
            scoped = [entry for entry in entries if entry.key.get("file") == record.file]
            if len(scoped) == 1:
                return scoped[0]
        elif all(entry.area is not None for entry in entries):
            smallest = sorted(entries, key=lambda entry: entry.area[2] - entry.area[1])
            if smallest[0].area[2] - smallest[0].area[1] < smallest[1].area[2] - smallest[1].area[1]:
                return smallest[0]
        self.undecided.append(f"type record {record.module}.{record.name} at {record.file}:{record.start[0]} "
                              f"qualifies for {len(entries)} SwiftCodeMetrics types: "
                              + ", ".join(key_description(entry.key) for entry in entries))
        return None

    # -- identities (design 3.6)

    def make_identities(self):
        self.stored = []              # results, in SCM's order, that are stored
        self.identity_of_key = {}     # (module entry target, key tuple) -> identity
        seen = {}
        for entry in self.results:
            target = self.target(entry.key["module"])
            if entry.is_group:
                if not any(fact.record is not None for fact in entry.facts):
                    self.tallies["extension groups none of whose facts joins (not stored)"] += 1
                    continue
                identity = (target, entry.path, "", "extensionGroup", "")
            else:
                if entry.primary is None:
                    continue
                scoped = self.file_scoped.get(entry.primary.index, False)
                type_file = entry.primary.file if scoped else ""
                scm_file = entry.key.get("file")
                if (scm_file is not None) != scoped or (scoped and scm_file != entry.primary.file):
                    self.exact(f"SwiftCodeMetrics and SwiftStats disagree on whether {entry.path} is file-scoped")
                identity = (target, entry.path, type_file, "nominal", entry.local_to)
            if identity in seen:
                # Reading 21: the two descriptions are masked.
                self.masked("SwiftCodeMetrics types ", " map to one identity; the second isn't stored")
                self.tallies["results dropped as a second of one identity"] += 1
                continue
            seen[identity] = entry
            entry.identity = identity
            self.stored.append(entry)
            self.identity_of_key[(entry.module["target"], key_tuple(entry.key))] = identity
        self.order = {identity: number for number, identity in enumerate(sorted(seen))}

    # -- values (design 2.3)

    def make_values(self):
        self.types = {}
        for entry in self.stored:
            result = entry.result
            sizes, wmc, cohesion, coupling = result["sizes"], result["wmc"], result["cohesion"], result["coupling"]
            if entry.is_group:
                first = min(entry.facts, key=lambda fact: (fact.file, fact.start))
                text = self.sources.text(first.file)
                file, line = first.file, (text.line_of(first.start) if text else None)
            else:
                file, line = entry.primary.file, entry.primary.start[0]
            values = {
                "kind": entry.kind,
                "isTest": self.is_test[entry.module["target"]],
                "file": file,
                "line": line,
                "caseCount": sizes.get("caseCount"),
                "wmcCognitive": wmc["cognitive"],
                "wmcDecisions": wmc["decisions"],
                "wmcIsDefaults": wmc["isDefaults"],
                "lcom4": cohesion.get("lcom4"),
                "lcom4NullReason": cohesion.get("nullReason"),
                "unresolvedTypeRefs": sorted(result["unresolvedTypeRefs"], key=nfc_order),
                "ambiguousTypeRefs": sorted(result["ambiguousTypeRefs"], key=nfc_order),
                "hasKnownAttachedMacro": result["hasKnownAttachedMacro"],
                "cycle": None,
            }
            values.update({name: sizes[name] for name in SIZE_COLUMNS})
            values.update({name: coupling[name] for name in COUPLING_COLUMNS})
            if (values["caseCount"] is None) != (entry.kind != "enum"):
                self.notes.append(f"{identity_text(entry.identity)}: caseCount {values['caseCount']!r} on a "
                                  f"{entry.kind} (stored as SwiftCodeMetrics gives it)")
            if (values["lcom4"] is None) == (values["lcom4NullReason"] is None):
                self.notes.append(f"{identity_text(entry.identity)}: lcom4 {values['lcom4']!r} with null reason "
                                  f"{values['lcom4NullReason']!r}")
            self.types[entry.identity] = values

    # -- edges (design 2.4)

    def make_edges(self):
        self.edges = {}               # (from identity, to identity) -> values
        self.edge_source = {}
        self.dropped = Counter()
        for target, module in self.modules.items():
            for edge in module["typeEdges"]:
                source = self.identity_of_key.get((target, key_tuple(edge["source"])))
                destination = self.identity_of_key.get((target, key_tuple(edge["target"])))
                if source is None or destination is None:
                    self.dropped[target] += 1
                    continue
                if (source, destination) in self.edges:
                    self.undecided.append(f"two SwiftCodeMetrics edges {identity_text(source)} -> "
                                          f"{identity_text(destination)}")
                    continue
                self.edges[(source, destination)] = {
                    "kinds": sorted(edge["kinds"]),
                    "targetClass": edge.get("targetClass"),
                    "weakOrUnowned": edge["isWeakOrUnowned"],
                    "references": 0,
                    "aliasOnly": False,
                    "file": None,
                    "line": None,
                }
                self.edge_source[(source, destination)] = edge
        for target, count in sorted(self.dropped.items()):
            # Reading 22: <module> is the target name.
            self.exact(f"{count} SwiftCodeMetrics type edges in {target} name a type that joins no type record; "
                       "they aren't stored")

    # -- reference attribution (design 2.4)

    def attribute(self, probe):
        identity_of_record = {}
        for entry in self.stored:
            for record in entry.records:
                identity_of_record[record.index] = entry.identity
        for index, fact in self.fact_of.items():
            if fact.holder is not None and fact.holder.identity is not None:
                identity_of_record[index] = fact.holder.identity
        credited = defaultdict(list)  # edge -> [(alias, position or None)]

        def credit(target, source, reference, position, how):
            destination = self.identity_of_key.get((target, key_tuple(reference["target"])))
            if destination is None:
                self.tallies[f"{how} references: target joins no stored type"] += 1
                return
            if (source, destination) not in self.edges:
                self.tallies[f"{how} references: no stored edge for the pair"] += 1
                return
            last = reference["spelling"].split(".")[-1]
            alias = last != reference["target"]["path"][-1] and last != "Self"
            credited[(source, destination)].append((alias, position))
            self.tallies[f"{how} references credited" + ("" if position else " without a position")] += 1

        for module in probe["modules"]:
            for function in module["functions"]:
                path = function["file"]
                for reference in function["typeReferences"]:
                    if reference.get("bucket") != "module" or reference.get("target") is None:
                        continue
                    offset = reference["utf8Offset"]
                    holding = [record for record in self.records_in[path]
                               if record.start_offset <= offset < record.end_offset]
                    if not holding:
                        self.tallies["function references: in no type declaration"] += 1
                        continue
                    innermost = max(holding, key=lambda record: (record.start_offset, -record.end_offset))
                    source = identity_of_record.get(innermost.index)
                    if source is None:
                        self.tallies["function references: innermost type record maps to no stored type"] += 1
                        continue
                    credit(module["target"], source, reference, (path, offset), "function")
        for entry in self.stored:
            candidates = [(record.file, record.start_offset, record.end_offset) for record in entry.records]
            candidates += [(fact.file, fact.start, fact.end) for fact in entry.facts]
            for reference in entry.result["declarationTypeReferences"]:
                if reference.get("bucket") != "module" or reference.get("target") is None:
                    continue
                offset = reference["utf8Offset"]
                holding = [candidate for candidate in candidates if candidate[1] <= offset < candidate[2]]
                position = (holding[0][0], offset) if len(holding) == 1 else None
                credit(entry.module["target"], entry.identity, reference, position, "declaration")
        for edge, references in credited.items():
            values = self.edges[edge]
            values["references"] = len(references)
            values["aliasOnly"] = all(alias for alias, _ in references)
            positioned = sorted(position for _, position in references if position is not None)
            if positioned:
                file, offset = positioned[0]
                values["file"], values["line"] = file, self.sources.text(file).line_of(offset)

    # -- cycles (design 2.4)

    def make_cycles(self):
        cycles = []
        for target, module in self.modules.items():
            for cycle in module["typeCycles"]:
                members = sorted({self.identity_of_key[(target, key_tuple(key))] for key in cycle
                                  if (target, key_tuple(key)) in self.identity_of_key})
                if len(members) < len(cycle):
                    self.tallies["cycle members that join no stored type"] += len(cycle) - len(members)
                if len(members) >= 2:
                    cycles.append(members)
                else:
                    self.notes.append(f"a SwiftCodeMetrics cycle of {len(cycle)} keeps {len(members)} stored "
                                      "members and isn't stored (reading 23)")
        cycles.sort(key=lambda members: (-len(members), members[0]))
        self.cycles = [{"number": number, "members": members} for number, members in enumerate(cycles, start=1)]
        for cycle in self.cycles:
            for member in cycle["members"]:
                if self.types[member]["cycle"] is not None:
                    self.undecided.append(f"{identity_text(member)} is in two cycles")
                self.types[member]["cycle"] = cycle["number"]

    # -- import pairs and unresolved extensions (design 2.5)

    def make_imports(self, probe):
        pairs = defaultdict(list)
        for module in probe["modules"]:
            source = self.target(module["module"])
            for fact in module["imports"]:
                pairs[(source, self.target(fact["module"]))].append(fact)
        self.module_edges = {}
        for pair, facts in pairs.items():
            self.module_edges[pair] = {
                "facts": len(facts),
                "conditionalFacts": sum(1 for fact in facts if fact.get("condition") is not None),
                "exportedFacts": sum(1 for fact in facts if fact["isExported"]),
                "conditions": sorted({fact["condition"] for fact in facts if fact.get("condition") is not None},
                                     key=nfc_order),
                "files": len({nfc(fact["file"]) for fact in facts}),
            }
        self.unresolved = []
        for module in probe["modules"]:
            for fact in module["unresolvedExtensions"]:
                text = self.sources.text(nfc(fact["file"]))
                self.unresolved.append({"module": self.target(module["module"]), "extendedType": fact["extendedType"],
                                        "file": nfc(fact["file"]),
                                        "line": text.line_of(fact["range"]["start"]) if text else None})

    def make_module_values(self, probe):
        self.module_values = {}
        for values in probe["packageAnalysis"]["modules"]:
            target = self.target(values["module"])
            entry = {name: values.get(name) for name in MODULE_VALUES if name != "importPairs"}
            entry["importPairs"] = sum(1 for source, _ in self.module_edges if source == target)
            self.module_values[target] = entry

    def check_raw_values(self):
        """Design 1.5: an unknown raw value warns; none is expected."""
        unknown = []
        unknown += [f"type kind {entry.kind!r}" for entry in self.results if entry.kind not in TYPE_KINDS]
        for edge in self.edge_source.values():
            unknown += [f"edge kind {kind!r}" for kind in edge["kinds"] if kind not in EDGE_KINDS]
            if edge.get("targetClass") not in TARGET_CLASSES:
                unknown.append(f"target class {edge.get('targetClass')!r}")
        unknown += [f"null reason {values['lcom4NullReason']!r}" for values in self.types.values()
                    if values["lcom4NullReason"] is not None and values["lcom4NullReason"] not in NULL_REASONS]
        # Reading 24: the warnings' nouns aren't pinned, so these are
        # listed as cases to decide, not as expected texts.
        self.undecided += [f"SwiftCodeMetrics gave an unknown {item}" for item in unknown]

    # -- what the scan JSON should hold

    def expected_json(self):
        types = []
        for identity in sorted(self.types):
            types.append(dict(identity_json(identity), **self.types[identity]))
        edges = []
        for (source, destination) in sorted(self.edges, key=lambda pair: (self.order[pair[0]], self.order[pair[1]])):
            edges.append(dict(self.edges[(source, destination)], **{"from": identity_json(source),
                                                                    "to": identity_json(destination)}))
        cycles = [{"number": cycle["number"], "members": [identity_json(member) for member in cycle["members"]]}
                  for cycle in self.cycles]
        module_edges = [dict({"fromModule": source, "toModule": destination}, **values)
                        for (source, destination), values in sorted(
                            self.module_edges.items(), key=lambda item: (nfc_order(item[0][0]), nfc_order(item[0][1])))]
        unresolved = sorted(self.unresolved, key=unresolved_order)
        return {"types": types, "typeEdges": edges, "typeCycles": cycles, "moduleEdges": module_edges,
                "unresolvedExtensions": unresolved}


def unresolved_order(row):
    return (nfc_order(row["module"]), nfc_order(row["file"]), row["line"] or 0, nfc_order(row["extendedType"]))


# --------------------------------------------------------------------------
# Step 4: comparing the scan JSON


def normalized(column, value):
    if column in BOOLEAN_COLUMNS and value in (0, 1, True, False):
        return bool(value)
    return value


def scan_identity(item):
    """An identity as the scan JSON spells it: flat or under `identity`;
    an absent typeFile or localTo reads as '' (reading 16)."""
    source = item.get("identity") if isinstance(item.get("identity"), dict) else item
    return (source.get("module"), source.get("typePath"), source.get("typeFile") or "",
            source.get("kindClass"), source.get("localTo") or "")


def compare_types(verdict, block, model):
    verdict.section("syntaxCoupling.types (design 2.3, 3.2-3.6)")
    theirs = block.get("types") or []
    allowed = set(TYPE_COLUMNS) | set(IDENTITY_FIELDS) | {"identity", "ordinal"}
    by_identity = {}
    differences = []
    for item in theirs:
        identity = scan_identity(item)
        if identity in by_identity:
            differences.append(f"{identity_text(identity)}: listed twice")
        by_identity[identity] = item
        differences += [f"{identity_text(identity)}: key {key!r} isn't a syntaxType column" for key in sorted(item)
                        if key not in allowed]
    for identity in sorted(set(model.types) | set(by_identity)):
        if identity not in by_identity:
            differences.append(f"{identity_text(identity)}: mine, not in the scan")
            continue
        if identity not in model.types:
            differences.append(f"{identity_text(identity)}: in the scan, not mine")
            continue
        item, mine = by_identity[identity], model.types[identity]
        for column in TYPE_COLUMNS:
            if normalized(column, item.get(column)) != mine[column]:
                differences.append(f"{identity_text(identity)}: {column} scan {item.get(column)!r}, mine {mine[column]!r}")
    verdict.result("every syntax type and every column equal the re-derived ones", not differences,
                   f"{len(model.types)} types" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    listed = [scan_identity(item) for item in theirs]
    verdict.result("types are listed in identity order (design 7.1: the list in code point order)",
                   listed == sorted(listed), "")
    ordinals = [item.get("ordinal") for item in theirs]
    if any(ordinal is not None for ordinal in ordinals):
        base = ordinals[0] if ordinals else 0
        verdict.result("ordinals follow the identity order", ordinals == list(range(base, base + len(ordinals)))
                       and base in (0, 1), f"from {base}")


def compare_edges(verdict, block, model):
    verdict.section("syntaxCoupling.typeEdges (design 2.4)")
    theirs = block.get("typeEdges") or []
    types = block.get("types") or []
    by_ordinal = {}
    for number, item in enumerate(types):
        by_ordinal[item.get("ordinal", number)] = scan_identity(item)
    allowed = set(EDGE_COLUMNS) | {"from", "to", "fromOrdinal", "toOrdinal"}
    differences = []
    listed = []
    by_pair = {}
    for item in theirs:
        if isinstance(item.get("from"), dict):
            pair = (scan_identity(item["from"]), scan_identity(item["to"]))
        else:
            pair = (by_ordinal.get(item.get("fromOrdinal")), by_ordinal.get(item.get("toOrdinal")))
        listed.append(pair)
        if pair in by_pair:
            differences.append(f"{pair}: listed twice")
        by_pair[pair] = item
        differences += [f"{pair}: key {key!r} isn't a syntaxTypeEdge column" for key in sorted(item) if key not in allowed]
    for pair in sorted(set(model.edges) | set(by_pair), key=lambda pair: tuple(str(part) for part in pair)):
        name = f"{identity_text(pair[0]) if pair[0] else pair[0]} -> {identity_text(pair[1]) if pair[1] else pair[1]}"
        if pair not in by_pair:
            differences.append(f"{name}: mine, not in the scan")
            continue
        if pair not in model.edges:
            differences.append(f"{name}: in the scan, not mine")
            continue
        for column in EDGE_COLUMNS:
            theirs_value = normalized(column, by_pair[pair].get(column))
            if theirs_value != model.edges[pair][column]:
                differences.append(f"{name}: {column} scan {by_pair[pair].get(column)!r}, mine {model.edges[pair][column]!r}")
    verdict.result("every stored edge and every column equal the re-derived ones", not differences,
                   f"{len(model.edges)} edges" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    known = all(pair[0] in model.order and pair[1] in model.order for pair in listed)
    verdict.result("edges are listed by (from ordinal, to ordinal)", known and listed == sorted(
        listed, key=lambda pair: (model.order[pair[0]], model.order[pair[1]])), "" if known else "unknown endpoints")


def compare_cycles(verdict, block, model):
    verdict.section("syntaxCoupling.typeCycles (design 2.4)")
    theirs = [{"number": item.get("number"), "members": [scan_identity(member) for member in item.get("members", [])]}
              for item in block.get("typeCycles") or []]
    differences = []
    for number in range(max(len(theirs), len(model.cycles))):
        mine = model.cycles[number] if number < len(model.cycles) else None
        their = theirs[number] if number < len(theirs) else None
        if mine != their:
            differences.append(f"position {number}: scan {their}, mine {mine}")
    verdict.result("the cycles, their numbers, order and members equal the re-derived ones", not differences,
                   f"{len(model.cycles)} cycles, sizes {[len(cycle['members']) for cycle in model.cycles]}"
                   if not differences else "")
    verdict.listing(differences)


def compare_rows(verdict, title, theirs, mine, key_of, columns, order_key, order_stated):
    """Rows keyed by `key_of`, every column equal; the list's order last."""
    differences = []
    by_key = {}
    for item in theirs:
        key = key_of(item)
        if key in by_key:
            differences.append(f"{key}: listed twice")
        by_key[key] = item
        differences += [f"{key}: key {name!r} isn't a column" for name in sorted(item) if name not in columns]
    mine_by_key = {key_of(item): item for item in mine}
    for key in sorted(set(by_key) | set(mine_by_key), key=str):
        if key not in by_key:
            differences.append(f"{key}: mine, not in the scan")
        elif key not in mine_by_key:
            differences.append(f"{key}: in the scan, not mine")
        else:
            differences += [f"{key}: {name} scan {by_key[key].get(name)!r}, mine {mine_by_key[key].get(name)!r}"
                            for name in columns if by_key[key].get(name) != mine_by_key[key].get(name)]
    verdict.result(title, not differences, f"{len(mine)} rows" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    in_order = list(theirs) == sorted(theirs, key=order_key)
    if order_stated:
        verdict.result("listed in the stated order", in_order, "")
    elif not in_order:
        verdict.info("note: not listed in the order of reading 25 (the design states none)")


def compare_module_rows(verdict, block, model):
    verdict.section("syntaxCoupling.moduleEdges and unresolvedExtensions (design 2.5)")
    mine = [dict({"fromModule": source, "toModule": destination}, **values)
            for (source, destination), values in model.module_edges.items()]
    compare_rows(verdict, "every import pair and its counts equal the re-derived ones (from ImportFact)",
                 block.get("moduleEdges") or [], mine, lambda item: (item.get("fromModule"), item.get("toModule")),
                 ["fromModule", "toModule"] + MODULE_EDGE_COLUMNS,
                 lambda item: (nfc_order(item.get("fromModule", "")), nfc_order(item.get("toModule", ""))), False)
    compare_rows(verdict, "every unresolved extension equals the re-derived ones",
                 block.get("unresolvedExtensions") or [], model.unresolved,
                 lambda item: tuple(item.get(name) for name in UNRESOLVED_COLUMNS), UNRESOLVED_COLUMNS,
                 lambda item: unresolved_order({name: item.get(name) or "" for name in UNRESOLVED_COLUMNS}), False)


def compare_cross_check(verdict, block):
    verdict.section("syntaxCoupling.crossCheck (the step-4 placeholder, design 12)")
    cross = block.get("crossCheck")
    not_compared = (cross or {}).get("notCompared") or {}
    if cross is None:
        verdict.result("the block holds crossCheck (design 7.4)", False, "absent")
    elif not_compared.get("reason") == "notBuilt":
        verdict.result("crossCheck reads the placeholder notBuilt", not_compared.get("text") ==
                       "the cross-check is not built yet", repr(not_compared.get("text")))
    else:
        verdict.info("note: crossCheck isn't the step-4 placeholder; the crosscheck mode (step 7) checks it")


def compare_rollups(verdict, scan, model):
    verdict.section("module values in the module-scope roll-ups (design 2.5, 8.3)")
    differences = []
    seen = set()
    for rollup in scan.get("rollups", []):
        coupling = rollup.get("coupling") or {}
        values = coupling.get("module")
        if rollup.get("scope") != "module":
            if values is not None:
                differences.append(f"{rollup.get('scope')} {rollup.get('name')}: coupling.module {values!r}, "
                                   "mine none (module scope only)")
            continue
        name = rollup.get("name")
        seen.add(name)
        mine = model.module_values.get(name)
        if mine is None or values is None:
            if (mine is None) != (values is None):
                differences.append(f"module {name}: coupling.module scan {values!r}, mine {mine!r}")
            continue
        differences += [f"module {name}: coupling.module.{key} scan {values.get(key)!r}, mine {mine[key]!r}"
                        for key in MODULE_VALUES if values.get(key) != mine[key]]
        differences += [f"module {name}: coupling.module.{key} isn't a module value" for key in sorted(values)
                        if key not in MODULE_VALUES]
    differences += [f"module {name}: SwiftCodeMetrics has values, the scan has no module roll-up"
                    for name in sorted(set(model.module_values) - seen)]
    verdict.result("every target's module values equal analyzePackage's, mapped to target names", not differences,
                   f"{len(model.module_values)} modules" if not differences else "")
    verdict.listing(differences)


# Design 3.7 (with 1.2-1.5's texts): how each warning family starts, and a
# test that keeps unrelated warnings out.
TYPE_WARNING_FAMILIES = [
    lambda text: text.startswith("SwiftCodeMetrics type ") and text.endswith(
        " joins no type record (inside a macro's arguments?)"),
    lambda text: text.startswith("type ") and text.endswith(" has no SwiftCodeMetrics type"),
    lambda text: text.startswith("extension of ") and text.endswith(" joins no SwiftCodeMetrics extension"),
    lambda text: text.startswith("SwiftCodeMetrics extension of ") and text.endswith(" joins no extension record"),
    lambda text: re.match(r"\d+ SwiftCodeMetrics type edges in ", text) is not None,
    lambda text: text.startswith("local type ") and ": its enclosing function joins no record" in text,
    lambda text: text.startswith("SwiftCodeMetrics types ") and text.endswith(" the second isn't stored"),
    lambda text: text.startswith("SwiftCodeMetrics reads "),
    lambda text: text.startswith("SwiftCodeMetrics and SwiftStats disagree on whether "),
    lambda text: text.startswith("SwiftCodeMetrics' module pass reordered the records of "),
    lambda text: text.startswith("unknown SwiftCodeMetrics ") and not text.startswith(
        "unknown SwiftCodeMetrics coupling status "),
    lambda text: text.startswith("targets ") and " share the C99 name " in text,
    lambda text: text.startswith("SwiftCodeMetrics' platform table wasn't found"),
]


def compare_type_warnings(verdict, scan, model):
    verdict.section("the type, edge and module warnings (design 3.7)")
    theirs = [warning["message"] for warning in scan.get("warnings", [])
              if any(family(warning["message"]) for family in TYPE_WARNING_FAMILIES)]
    expected = list(model.warnings)
    if scan.get("metrics", {}).get("platformTable") == "missing":
        expected.append(("SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in ", ""))
    unmatched = list(theirs)
    missing = []
    for prefix, suffix in expected:
        for number, text in enumerate(unmatched):
            if (suffix is None and text == prefix) or (suffix is not None and text.startswith(prefix)
                                                       and text.endswith(suffix)):
                del unmatched[number]
                break
        else:
            missing.append(prefix + ("" if suffix is None else "…" + suffix))
    differences = [f"mine, not the scan's: {text}" for text in missing]
    differences += [f"the scan's, not mine: {text}" for text in unmatched]
    verdict.result("the scan's section 3.7 warnings are exactly the rules'", not differences,
                   f"{len(expected)} expected" if not differences else "")
    verdict.listing(differences)


def check_undecided(verdict, model):
    verdict.section("cases the design's words leave undecided (each is a design question)")
    verdict.result("the rules of 2.3-3.9 decide every case of this package", not model.undecided,
                   f"{len(model.undecided)} cases" if model.undecided else "")
    verdict.listing(model.undecided)
    for note in model.notes[:LISTED] if not verdict.show_all else model.notes:
        verdict.info(f"note: {note}")
    if len(model.notes) > LISTED and not verdict.show_all:
        verdict.info(f"note: ... and {len(model.notes) - LISTED} more notes (--all lists them)")


def tally_types(verdict, model):
    verdict.section("tally by rule, types (design 10.4 step 3)")
    kinds = Counter((identity[3], model.types[identity]["kind"]) for identity in model.types)
    for (kind_class, kind), count in sorted(kinds.items()):
        verdict.info(f"{count:>7}  {kind_class} {kind}")
    verdict.info(f"{sum(1 for identity in model.types if identity[4]):>7}  local types")
    verdict.info(f"{sum(1 for identity in model.types if identity[2]):>7}  file-scoped types")
    nulls = Counter()
    for values in model.types.values():
        if values["caseCount"] is None:
            nulls[f"caseCount null ({values['kind']})"] += 1
        if values["lcom4"] is None:
            nulls[f"lcom4 null ({values['lcom4NullReason']})"] += 1
    for reason, count in sorted(nulls.items()):
        verdict.info(f"{count:>7}  {reason}")
    edges_without = sum(1 for values in model.edges.values() if values["file"] is None)
    verdict.info(f"{len(model.edges):>7}  edges stored ({sum(model.dropped.values())} dropped, "
                 f"{edges_without} without a position, "
                 f"{sum(1 for values in model.edges.values() if values['aliasOnly'])} alias-only)")
    verdict.info(f"{len(model.cycles):>7}  cycles; {len(model.module_edges)} import pairs; "
                 f"{len(model.unresolved)} unresolved extensions; {len(model.module_values)} modules")
    for reason, count in sorted(model.tallies.items()):
        verdict.info(f"{count:>7}  {reason}")
    # Design 9.2's invariants, on the re-derived values (information: they
    # are SwiftCodeMetrics' facts, not the scan's).
    out_edges = Counter(source for source, _ in model.edges)
    in_sources = defaultdict(set)
    for source, destination in model.edges:
        in_sources[destination].add(source)
    dropped_modules = {target for target, count in model.dropped.items() if count}
    breaks = Counter()
    for identity, values in model.types.items():
        if values["ceTotal"] != sum(values[name] for name in ("ceConcrete", "ceProtocol", "ceView", "ceNamespace")):
            breaks["ceTotal isn't the sum of its four classes"] += 1
        if identity[0] in dropped_modules:
            continue
        if values["ceTotal"] != out_edges[identity]:
            breaks["ceTotal isn't the number of stored out-edges"] += 1
        if values["caWithinModule"] != len(in_sources[identity]):
            breaks["caWithinModule isn't the number of distinct stored in-edge sources"] += 1
    verdict.info("invariants of design 9.2: " + (", ".join(f"{reason} on {count}" for reason, count in
                                                         sorted(breaks.items())) or "hold on every type"))


# --------------------------------------------------------------------------
# Step 4: the store's syntax tables (design 7.1; written from step 5)


def store_rows(database, table, snapshot):
    cursor = database.execute(f"SELECT * FROM {table} WHERE snapshotId = ?", (snapshot,))
    names = [column[0] for column in cursor.description]
    rows = []
    for values in cursor.fetchall():
        row = dict(zip(names, values))
        for column in JSON_COLUMNS & set(row):
            if row[column] is not None:
                try:
                    row[column] = json.loads(row[column])
                except ValueError:
                    row[column] = ("not JSON", row[column])
        for column in BOOLEAN_COLUMNS & set(row):
            row[column] = normalized(column, row[column])
        rows.append(row)
    return rows


def check_store_syntax(verdict, model, database, snapshot):
    verdict.section("the v7 syntax tables and module roll-up metrics (design 7.1, 8.3)")
    tables = {row[0] for row in database.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    needed = ["syntaxType", "syntaxTypeEdge", "syntaxModuleEdge", "syntaxUnresolvedExtension"]
    missing = [table for table in needed if table not in tables]
    verdict.result("the store has the four syntax tables", not missing, ", ".join(missing))
    if missing:
        return
    types = sorted(store_rows(database, "syntaxType", snapshot), key=lambda row: row["ordinal"])
    identity_of = {row["ordinal"]: tuple(row[name] if row[name] is not None else "" for name in IDENTITY_FIELDS)
                   for row in types}
    differences = []
    stored = {identity_of[row["ordinal"]]: row for row in types}
    for identity in sorted(set(stored) | set(model.types)):
        if identity not in stored or identity not in model.types:
            differences.append(f"{identity_text(identity)}: {'mine' if identity in model.types else 'stored'} only")
            continue
        differences += [f"{identity_text(identity)}: {column} store {stored[identity][column]!r}, mine "
                        f"{model.types[identity][column]!r}" for column in TYPE_COLUMNS
                        if stored[identity].get(column) != model.types[identity][column]]
    ordinals = [row["ordinal"] for row in types]
    listed = [identity_of[ordinal] for ordinal in ordinals]
    if listed != sorted(listed) or (ordinals and ordinals != list(range(ordinals[0], ordinals[0] + len(ordinals)))):
        differences.append("syntaxType ordinals don't follow the identity order")
    edges = {}
    for row in store_rows(database, "syntaxTypeEdge", snapshot):
        edges[(identity_of.get(row["fromOrdinal"]), identity_of.get(row["toOrdinal"]))] = row
    for pair in sorted(set(edges) | set(model.edges), key=str):
        if pair not in edges or pair not in model.edges:
            differences.append(f"edge {pair}: {'mine' if pair in model.edges else 'stored'} only")
            continue
        differences += [f"edge {identity_text(pair[0])} -> {identity_text(pair[1])}: {column} store "
                        f"{edges[pair][column]!r}, mine {model.edges[pair][column]!r}" for column in EDGE_COLUMNS
                        if edges[pair].get(column) != model.edges[pair][column]]
    module_edges = {(row["fromModule"], row["toModule"]): row for row in store_rows(database, "syntaxModuleEdge",
                                                                                     snapshot)}
    for pair in sorted(set(module_edges) | set(model.module_edges)):
        if pair not in module_edges or pair not in model.module_edges:
            differences.append(f"import pair {pair}: {'mine' if pair in model.module_edges else 'stored'} only")
            continue
        differences += [f"import pair {pair}: {column} store {module_edges[pair][column]!r}, mine "
                        f"{model.module_edges[pair][column]!r}" for column in MODULE_EDGE_COLUMNS
                        if module_edges[pair][column] != model.module_edges[pair][column]]
    stored_unresolved = Counter(tuple(row[name] for name in UNRESOLVED_COLUMNS)
                                for row in store_rows(database, "syntaxUnresolvedExtension", snapshot))
    mine_unresolved = Counter(tuple(row[name] for name in UNRESOLVED_COLUMNS) for row in model.unresolved)
    if stored_unresolved != mine_unresolved:
        differences.append(f"unresolved extensions: store {sorted(stored_unresolved)}, mine {sorted(mine_unresolved)}")
    metrics = {(row[0], row[1]): (row[2], row[3]) for row in database.execute(
        "SELECT name, metric, value, collector FROM rollupMetric WHERE snapshotId = ? AND scope = 'module' "
        "AND metric LIKE 'coupling.module.%'", (snapshot,))}
    mine_metrics = {(module, f"coupling.module.{name}"): (float(value), "swiftstats")
                    for module, values in model.module_values.items() for name, value in values.items()
                    if value is not None}
    for key in sorted(set(metrics) | set(mine_metrics)):
        if metrics.get(key) != mine_metrics.get(key):
            differences.append(f"rollupMetric {key}: store {metrics.get(key)!r}, mine {mine_metrics.get(key)!r}")
    verdict.result(f"snapshot {snapshot}: every syntax row and module metric equals the re-derived ones",
                   not differences, f"{len(types)} types, {len(edges)} edges, {len(module_edges)} pairs, "
                   f"{len(metrics)} metrics" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)


def check_syntax_coupling(verdict, scan, model):
    verdict.section("syntaxCoupling's presence (design 4)")
    block = scan.get("syntaxCoupling")
    present = scan.get("metrics", {}).get("couplingDefinition") is not None
    verdict.result("syntaxCoupling is present exactly when metrics.couplingDefinition is set",
                   (block is not None) == present, "present" if block is not None else "absent")
    if block is None:
        return
    unknown = sorted(set(block) - {"types", "typeEdges", "typeCycles", "moduleEdges", "unresolvedExtensions",
                                   "crossCheck"})
    verdict.result("the block holds only design 7.4's lists", not unknown, ", ".join(unknown))
    compare_types(verdict, block, model)
    compare_edges(verdict, block, model)
    compare_cycles(verdict, block, model)
    compare_module_rows(verdict, block, model)
    compare_cross_check(verdict, block)


# --------------------------------------------------------------------------
# Step 5: the rows mode (design 7.1-7.5, 4, 8.3; 5.4's two index tables)
#
# Inputs this mode trusts: the scan JSON that saved the snapshot, and the
# store. It runs no tool and needs no probe: every v7 row of the snapshot
# must say what the scan JSON says (design 7.2: a fresh scan builds its
# report from the rows it writes, and every field of `syntaxCoupling` comes
# from a stored column, choice 11), and the stored report blob must hold
# the same coupling JSON (design 6.8, 7.2). The values themselves are the
# `syntax` mode's business; this mode checks that storing them loses,
# adds and bends nothing.

# Design 7.1 / 5.4: each v7 table's columns, the ones the design marks
# NULL, its primary key, its UNIQUE constraints and the indexes it names.
V7_TABLES = {
    "syntaxType": {
        "columns": ["snapshotId", "ordinal"] + IDENTITY_FIELDS + TYPE_COLUMNS,
        "nullable": {"caseCount", "lcom4", "lcom4NullReason", "cycle"},
        "primaryKey": ["snapshotId", "ordinal"],
        "unique": [["snapshotId"] + IDENTITY_FIELDS],
        "indexes": [],
    },
    "syntaxTypeEdge": {
        "columns": ["snapshotId", "fromOrdinal", "toOrdinal"] + EDGE_COLUMNS,
        "nullable": {"file", "line"},
        "primaryKey": ["snapshotId", "fromOrdinal", "toOrdinal"],
        "unique": [],
        "indexes": [["snapshotId", "toOrdinal"]],
    },
    "syntaxModuleEdge": {
        "columns": ["snapshotId", "fromModule", "toModule"] + MODULE_EDGE_COLUMNS,
        "nullable": set(),
        "primaryKey": ["snapshotId", "fromModule", "toModule"],
        "unique": [],
        "indexes": [],
    },
    "syntaxUnresolvedExtension": {
        "columns": ["snapshotId"] + UNRESOLVED_COLUMNS,
        "nullable": set(),
        "primaryKey": ["snapshotId", "module", "file", "line", "extendedType"],
        "unique": [],
        "indexes": [],
    },
    "typeEdge": {
        "columns": ["snapshotId", "ordinal", "toUsr", "toModule", "toTypePath", "toTypeFile",
                    "fromUsr", "fromModule", "fromTypePath", "fromTypeFile", "fromContainer",
                    "mask", "file", "line", "column"],
        "nullable": {"fromUsr", "fromModule", "fromTypePath", "fromTypeFile", "fromContainer", "file", "line", "column"},
        "primaryKey": ["snapshotId", "ordinal"],
        "unique": [["snapshotId", "toUsr", "fromUsr", "fromContainer"]],
        "indexes": [["snapshotId", "toModule", "toTypePath", "toTypeFile"]],
    },
    "indexSystemModule": {
        "columns": ["snapshotId", "module", "systemModule"],
        "nullable": set(),
        "primaryKey": ["snapshotId", "module", "systemModule"],
        "unique": [],
        "indexes": [],
    },
}
SYNTAX_TABLES = ["syntaxType", "syntaxTypeEdge", "syntaxModuleEdge", "syntaxUnresolvedExtension"]
INDEX_EDGE_TABLES = ["typeEdge", "indexSystemModule"]
# Design 7.1: the stored couplingStatus values, and the two TEXT columns
# among the 25 (the rest are INTEGER).
STORED_STATUSES = {"computed", "throughAccessors", "notApplicable"}
TEXT_FUNCTION_COLUMNS = {"couplingStatus", "commonCouplingNames"}
# The 25 columns by JSON group (design 2.1): a group is null or whole.
FUNCTION_GROUPS = {
    group: [name for name, path in STORE_COLUMNS if path.split(".")[0].rstrip("#") == group]
    for group in ("fanOut", "parameters", "common")
}
KIND_CLASSES = {"nominal", "extensionGroup"}
# Design 5.2: the mask's named bits, in bit order; every other bit is
# reserved, and a stored mask with one is damaged.
MASK_BITS = [(0, "edge"), (1, "sameTarget"), (2, "otherTarget"), (3, "ownerTarget"), (4, "foreignTarget"),
             (5, "nested"), (8, "implicit"), (9, "typeMention"), (10, "siteQualifier"), (11, "siteSignature"),
             (12, "siteExtensionHead"), (13, "sitePlain"), (14, "memberCase"), (15, "member")]
NAMED_MASK = sum(1 << bit for bit, _ in MASK_BITS)
SITE_BITS = (1 << 10) | (1 << 11) | (1 << 12) | (1 << 13)
# Design 5.1: a container referrer's description starts with one of these.
CONTAINER_PREFIXES = ("record:", "symbol:", "type:", "file:")
TYPE_EDGE_FROM = ["fromUsr", "fromModule", "fromTypePath", "fromTypeFile"]


def mask_names(mask):
    return [name for bit, name in MASK_BITS if mask & (1 << bit)]


def table_shape(database, table):
    """A table's columns (type, NOT NULL, primary-key position), its
    indexes (columns, unique) and its foreign keys, as SQLite reports them."""
    columns = {row[1]: {"type": (row[2] or "").upper(), "notnull": bool(row[3]), "pk": row[5]}
               for row in database.execute(f'PRAGMA table_info("{table}")')}
    indexes = []
    for row in database.execute(f'PRAGMA index_list("{table}")'):
        names = [info[2] for info in database.execute(f'PRAGMA index_info("{row[1]}")')]
        indexes.append((names, bool(row[2])))
    keys = [{"from": row[3], "table": row[2], "to": row[4], "onDelete": (row[6] or "").upper()}
            for row in database.execute(f'PRAGMA foreign_key_list("{table}")')]
    return columns, indexes, keys


def check_rows_schema(verdict, database):
    """Design 7.1 and 7.3's shape: user_version 7, migration v7, the six
    tables with their columns, NULLs, keys, indexes and cascade, and the 25
    function columns. Returns the tables that exist."""
    verdict.section("the v7 schema (design 7.1, 5.4)")
    version = database.execute("PRAGMA user_version").fetchone()[0]
    verdict.result("PRAGMA user_version is 7", version == 7, str(version))
    try:
        migrations = [row[0] for row in database.execute("SELECT identifier FROM grdb_migrations")]
    except sqlite3.Error:
        migrations = []
    verdict.result("migration v7 is registered (grdb_migrations)", "v7" in migrations, ", ".join(migrations))
    tables = {row[0] for row in database.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
    present = set()
    for table, shape in V7_TABLES.items():
        if table not in tables:
            verdict.result(f"{table} exists", False, "absent")
            continue
        present.add(table)
        columns, indexes, keys = table_shape(database, table)
        problems = [f"no column {name}" for name in shape["columns"] if name not in columns]
        problems += [f"{name} is NOT NULL, the design stores nulls in it" for name in sorted(shape["nullable"])
                     if name in columns and columns[name]["notnull"]]
        primary = [name for name, info in sorted(columns.items(), key=lambda item: item[1]["pk"]) if info["pk"]]
        if primary != shape["primaryKey"]:
            problems.append(f"primary key {primary}, design {shape['primaryKey']}")
        for unique in shape["unique"]:
            if not any(is_unique and set(names) == set(unique) for names, is_unique in indexes):
                problems.append(f"no UNIQUE({', '.join(unique)})")
        for index in shape["indexes"]:
            if not any(names == index for names, _ in indexes):
                problems.append(f"no INDEX({', '.join(index)})")
        if not any(key["from"] == "snapshotId" and key["table"] == "snapshot" and key["onDelete"] == "CASCADE"
                   for key in keys):
            problems.append("snapshotId isn't REFERENCES snapshot ON DELETE CASCADE")
        verdict.result(f"{table} has design 7.1's columns, NULLs, keys and indexes", not problems, "; ".join(problems))
        extra = sorted(set(columns) - set(shape["columns"]))
        loose = sorted(name for name in shape["columns"] if name in columns and name not in shape["nullable"]
                       and name != "snapshotId" and not columns[name]["notnull"] and not columns[name]["pk"])
        if extra:
            verdict.info(f"note: {table} has columns the design doesn't list: {', '.join(extra)}")
        if loose:
            verdict.info(f"note (reading 40): {table} allows NULL in columns the design doesn't mark NULL: "
                         f"{', '.join(loose)}")
    columns = table_shape(database, "function")[0] if "function" in tables else {}
    problems = []
    for name, _ in STORE_COLUMNS:
        if name not in columns:
            problems.append(f"no column {name}")
            continue
        wanted = "TEXT" if name in TEXT_FUNCTION_COLUMNS else "INTEGER"
        if columns[name]["type"] != wanted or columns[name]["notnull"]:
            problems.append(f"{name} is {columns[name]['type']}{' NOT NULL' if columns[name]['notnull'] else ''}, "
                            f"design {wanted} NULL")
    verdict.result("function has the 25 v7 columns, each NULL, with design 7.1's types", not problems,
                   "; ".join(problems))
    if not problems:
        present.add("function")
    return present


def pick_snapshot(verdict, database, scan, wanted):
    """The snapshot to compare: --snapshot, else the scan's package's newest
    (reading 9). None, with a FAIL, when there is none."""
    verdict.section("the snapshot")
    snapshot = wanted
    if snapshot is None:
        snapshot = database.execute("SELECT max(id) FROM snapshot WHERE package = ?", (scan.get("package"),)).fetchone()[0]
    row = None if snapshot is None else database.execute(
        "SELECT package, commitHash, date, reportSchemaVersion FROM snapshot WHERE id = ?", (snapshot,)).fetchone()
    if row is None:
        verdict.result("the snapshot is stored", False, f"package {scan.get('package')!r}, id {snapshot!r}")
        return None
    package, commit, date, schema = row
    verdict.info(f"snapshot {snapshot}: {package} at {(commit or 'no commit')[:10]}, {date}")
    verdict.result("the snapshot is the scan JSON's package", package == scan.get("package"), package)
    verdict.result("snapshot.reportSchemaVersion is the scan JSON's schemaVersion", schema == scan.get("schemaVersion"),
                   f"store {schema}, scan JSON {scan.get('schemaVersion')}")
    return snapshot


def stored_report(database, snapshot):
    """The snapshot's stored report blob, inflated and parsed, or a reason."""
    import zlib

    row = database.execute("SELECT schemaVersion, encoding, uncompressedLength, data FROM report WHERE snapshotId = ?",
                           (snapshot,)).fetchone()
    if row is None:
        return None, "no report row"
    schema, encoding, length, data = row
    if encoding != "deflate":
        return None, f"encoding {encoding!r}"
    try:
        text = zlib.decompress(data, -15)
    except zlib.error as error:
        return None, f"doesn't inflate as raw DEFLATE: {error}"
    if len(text) != length:
        return None, f"inflates to {len(text)} bytes, the row says {length}"
    try:
        return json.loads(text), f"schema {schema}, {length} bytes, {len(data)} compressed"
    except ValueError as error:
        return None, f"isn't JSON: {error}"


def json_differences(theirs, mine, path, out):
    """Every path where two JSON values differ (`theirs` the stored one)."""
    if isinstance(theirs, dict) and isinstance(mine, dict):
        for key in sorted(set(theirs) | set(mine)):
            if key not in theirs or key not in mine:
                out.append(f"{path}.{key}: only in the {'stored report' if key in theirs else 'scan JSON'}")
            else:
                json_differences(theirs[key], mine[key], f"{path}.{key}", out)
    elif isinstance(theirs, list) and isinstance(mine, list):
        if len(theirs) != len(mine):
            out.append(f"{path}: {len(theirs)} items stored, {len(mine)} in the scan JSON")
        for number, (one, other) in enumerate(zip(theirs, mine)):
            json_differences(one, other, f"{path}[{number}]", out)
    elif type(theirs) is not type(mine) or theirs != mine:
        out.append(f"{path}: stored {theirs!r}, scan JSON {mine!r}")


def coupling_parts(report):
    """The parts of a scan report M7b adds (design 7.4), keyed for
    comparison: records and roll-ups by key, so their order is the scan's."""
    index = report.get("index") or {}
    return {
        "schemaVersion": report.get("schemaVersion"),
        "metrics": {name: (report.get("metrics") or {}).get(name)
                    for name in ("couplingDefinition", "platformTable", "swiftSyntax")},
        "syntaxCoupling": report.get("syntaxCoupling"),
        "records[].coupling": {record.get("key"): record.get("coupling") for record in report.get("records", [])},
        "rollups[].coupling": {f"{rollup.get('scope')} {rollup.get('name')}": rollup.get("coupling")
                               for rollup in report.get("rollups", [])},
        "index.typeEdges": index.get("typeEdges"),
        "index.systemModules": index.get("systemModules"),
    }


def check_rows_report(verdict, database, scan, snapshot):
    verdict.section("the stored report holds the scan JSON's coupling (design 6.8, 7.2)")
    report, detail = stored_report(database, snapshot)
    verdict.result("the stored report inflates and reads", report is not None, detail)
    if report is None:
        return
    differences = []
    json_differences(coupling_parts(report), coupling_parts(scan), "report", differences)
    verdict.result("its schemaVersion, metrics fields, syntaxCoupling, records' and roll-ups' coupling and index "
                   "typeEdges/systemModules equal the scan JSON's", not differences,
                   "" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    whole = []
    json_differences(report, scan, "report", whole)
    verdict.info("the whole stored report equals the scan JSON" if not whole else
                 f"note: the whole stored report differs from the scan JSON in {len(whole)} places outside "
                 "M7b's parts (information; M7b doesn't own them)")


def check_rows_presence(verdict, database, scan, snapshot, present):
    """Design 4 and 7.2: `syntaxCoupling` exactly when couplingDefinition
    is set; a snapshot without it holds no v7 coupling rows. Design 4: the
    swiftstats options record the platform table."""
    verdict.section("presence (design 4, 7.2)")
    metrics = scan.get("metrics") or {}
    defined = metrics.get("couplingDefinition") is not None
    block = scan.get("syntaxCoupling")
    verdict.result("syntaxCoupling is present exactly when metrics.couplingDefinition is set",
                   (block is not None) == defined, "present" if block is not None else "absent")
    if not defined:
        counts = {table: database.execute(f'SELECT count(*) FROM "{table}" WHERE snapshotId = ?',
                                          (snapshot,)).fetchone()[0] for table in SYNTAX_TABLES if table in present}
        verdict.result("a snapshot from before M7b holds no syntax rows", not any(counts.values()),
                       ", ".join(f"{table} {count}" for table, count in counts.items() if count))
    row = database.execute("SELECT options FROM collectorRun WHERE snapshotId = ? AND name = 'swiftstats'",
                           (snapshot,)).fetchone()
    try:
        options = json.loads(row[0]) if row else None
    except ValueError:
        options = None
    if not defined:
        return
    wanted = f"coupling platform table: {metrics.get('platformTable')}"
    lead = [number for number, option in enumerate(options or [])
            if isinstance(option, str) and option.startswith("swiftlint ignores case statements: ")]
    placed = bool(options) and wanted in options and bool(lead) and options.index(wanted) == lead[0] + 1
    verdict.result(f"the swiftstats collector's stored options hold {wanted!r} right after the swiftlint "
                   "setting", placed, "" if placed else repr(options))


def check_rows_functions(verdict, scan, database, snapshot):
    verdict.section("the 25 v7 function columns against records[].coupling (design 7.1, 7.5)")
    names = [name for name, _ in STORE_COLUMNS]
    rows = {}
    duplicates = []
    for values in database.execute(f"SELECT key, {', '.join(chr(34) + name + chr(34) for name in names)} "
                                   "FROM function WHERE snapshotId = ?", (snapshot,)):
        if values[0] in rows:
            duplicates.append(values[0])
        rows[values[0]] = dict(zip(names, values[1:]))
    differences = [f"{key}: two function rows" for key in duplicates]
    malformed = []
    counted = Counter()
    listed = set()
    for record in scan.get("records", []):
        key = record.get("key")
        listed.add(key)
        block = record.get("coupling")
        counted["with a block" if block is not None else "without"] += 1
        if block is not None:
            differences += [f"{key}: {path} in the scan's block, not a stored column (choice 11)"
                            for path in extra_paths(block)]
        if key not in rows:
            differences.append(f"{key}: no function row")
            continue
        stored = dict(rows[key])
        names_text = stored["commonCouplingNames"]
        if names_text is not None:
            try:
                stored["commonCouplingNames"] = json.loads(names_text)
            except ValueError:
                malformed.append(f"{key}: commonCouplingNames isn't JSON: {names_text!r}")
        for name, path in STORE_COLUMNS:
            mine = store_value(block, path)
            if stored[name] != mine or type(stored[name]) is not type(mine):
                differences.append(f"{key}: {name} stored {stored[name]!r}, scan JSON {mine!r}")
        malformed += function_row_problems(key, stored)
    differences += [f"{key}: a function row the scan JSON doesn't list" for key in sorted(set(rows) - listed)]
    verdict.result(f"every record's 25 columns hold its coupling block ({counted['with a block']} with a block, "
                   f"{counted['without']} without)", not differences,
                   f"{len(rows)} rows" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    verdict.result("the stored columns are well formed (status values, groups null or whole, names JSON sorted "
                   "and counted)", not malformed, "" if not malformed else f"{len(malformed)} rows")
    verdict.listing(malformed)


def function_row_problems(key, stored):
    """Design 7.1 / 7.5's rules for one row's 25 columns, on their own."""
    problems = []
    status = stored["couplingStatus"]
    if status is None:
        filled = [name for name in stored if name != "couplingStatus" and stored[name] is not None]
        if filled:
            problems.append(f"{key}: couplingStatus is null but {', '.join(filled)} hold values (design 7.5)")
        return problems
    if status not in STORED_STATUSES:
        problems.append(f"{key}: couplingStatus {status!r} isn't one of {sorted(STORED_STATUSES)}")
    for group, columns in FUNCTION_GROUPS.items():
        nulls = [stored[name] is None for name in columns]
        if any(nulls) and not all(nulls):
            problems.append(f"{key}: the {group} columns are partly null")
    names = stored["commonCouplingNames"]
    if isinstance(names, dict):
        if sorted(names) != sorted(COMMON):
            problems.append(f"{key}: commonCouplingNames' keys {sorted(names)}")
        for name, column in zip(COMMON, ["globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs",
                                         "singletonRefs"]):
            values = names.get(name)
            if not isinstance(values, list) or not all(isinstance(value, str) for value in values):
                problems.append(f"{key}: commonCouplingNames.{name} isn't a list of names")
                continue
            if values != sorted(values, key=nfc_order):
                problems.append(f"{key}: commonCouplingNames.{name} isn't sorted by NFC.precedes")
            if stored[column] != len(values):
                problems.append(f"{key}: {column} {stored[column]!r}, commonCouplingNames.{name} lists {len(values)}")
    elif names is not None:
        problems.append(f"{key}: commonCouplingNames isn't a JSON object")
    return problems


def sorted_names(values, key=nfc_order):
    return isinstance(values, list) and all(isinstance(value, str) for value in values) \
        and values == sorted(values, key=key)


def check_rows_types(verdict, scan, database, snapshot):
    """syntaxType against `types`, syntaxTypeEdge against `typeEdges`, and
    `typeCycles` against the cycles rebuilt from syntaxType.cycle (design
    7.1). Returns the stored ordinals' identities."""
    block = scan.get("syntaxCoupling") or {}
    verdict.section("syntaxType against syntaxCoupling.types (design 2.3, 3.6, 7.1)")
    rows = sorted(store_rows(database, "syntaxType", snapshot), key=lambda row: row["ordinal"])
    identity_of = {}
    problems = []
    for row in rows:
        identity = tuple(row[name] for name in IDENTITY_FIELDS)
        if any(part is None for part in identity):
            problems.append(f"ordinal {row['ordinal']}: an identity part is NULL ('' is the empty part, design 3.6)")
        identity_of[row["ordinal"]] = tuple("" if part is None else part for part in identity)
        name = identity_text(identity_of[row["ordinal"]])
        if row["kind"] not in TYPE_KINDS:
            problems.append(f"{name}: kind {row['kind']!r}")
        if row["kindClass"] not in KIND_CLASSES or (row["kindClass"] == "extensionGroup") != (
                row["kind"] == "extension_group"):
            problems.append(f"{name}: kindClass {row['kindClass']!r} with kind {row['kind']!r}")
        if row["lcom4NullReason"] not in NULL_REASONS + [None]:
            problems.append(f"{name}: lcom4NullReason {row['lcom4NullReason']!r}")
        if (row["lcom4"] is None) == (row["lcom4NullReason"] is None):
            problems.append(f"{name}: lcom4 {row['lcom4']!r} with lcom4NullReason {row['lcom4NullReason']!r}")
        for column in ("unresolvedTypeRefs", "ambiguousTypeRefs"):
            if not sorted_names(row[column]):
                problems.append(f"{name}: {column} isn't a JSON array of names sorted by NFC.precedes")
    ordinals = [row["ordinal"] for row in rows]
    listed = [identity_of[ordinal] for ordinal in ordinals]
    if listed != sorted(listed):
        problems.append("the ordinals don't follow the identity order (design 7.1: code point order)")
    base = ordinals[0] if ordinals else 0
    if ordinals != list(range(base, base + len(ordinals))) or base not in (0, 1):
        problems.append(f"the ordinals aren't consecutive from 0 or 1: {ordinals[:5]}…")
    verdict.result("the stored rows are well formed (identities, enums, lcom4 or its reason, sorted names, "
                   "ordinals in identity order)", not problems, f"{len(rows)} rows, ordinals from {base}"
                   if not problems else f"{len(problems)} problems")
    verdict.listing(problems)
    stored = {identity_of[row["ordinal"]]: row for row in rows}
    theirs = block.get("types") or []
    allowed = set(TYPE_COLUMNS) | set(IDENTITY_FIELDS) | {"identity", "ordinal"}
    differences = []
    by_identity = {}
    for number, item in enumerate(theirs):
        identity = scan_identity(item)
        if identity in by_identity:
            differences.append(f"{identity_text(identity)}: listed twice in the scan JSON")
        by_identity[identity] = item
        differences += [f"{identity_text(identity)}: key {key!r} isn't a syntaxType column (choice 11)"
                        for key in sorted(item) if key not in allowed]
        if "ordinal" in item and identity in stored and item["ordinal"] != stored[identity]["ordinal"]:
            differences.append(f"{identity_text(identity)}: ordinal {item['ordinal']!r}, stored "
                               f"{stored[identity]['ordinal']!r}")
    for identity in sorted(set(stored) | set(by_identity)):
        if identity not in stored or identity not in by_identity:
            differences.append(f"{identity_text(identity)}: {'stored' if identity in stored else 'scan JSON'} only")
            continue
        differences += [f"{identity_text(identity)}: {column} stored {stored[identity][column]!r}, scan JSON "
                        f"{by_identity[identity].get(column)!r}" for column in TYPE_COLUMNS
                        if stored[identity][column] != normalized(column, by_identity[identity].get(column))]
    in_order = [scan_identity(item) for item in theirs] == listed
    verdict.result("every syntax type and every column equal the scan JSON's", not differences,
                   f"{len(stored)} types" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    verdict.result("the scan JSON lists the types in ordinal order", in_order, "")
    check_rows_edges(verdict, block, database, snapshot, identity_of)
    check_rows_cycles(verdict, block, rows, identity_of)
    return identity_of


def check_rows_edges(verdict, block, database, snapshot, identity_of):
    verdict.section("syntaxTypeEdge against syntaxCoupling.typeEdges (design 2.4, 7.1)")
    ordinal_of = {identity: ordinal for ordinal, identity in identity_of.items()}
    stored = {}
    problems = []
    for row in store_rows(database, "syntaxTypeEdge", snapshot):
        pair = (identity_of.get(row["fromOrdinal"]), identity_of.get(row["toOrdinal"]))
        if None in pair:
            problems.append(f"({row['fromOrdinal']}, {row['toOrdinal']}): an ordinal no syntaxType row holds")
            continue
        stored[pair] = row
        name = f"{identity_text(pair[0])} -> {identity_text(pair[1])}"
        if not (isinstance(row["kinds"], list) and row["kinds"] and set(row["kinds"]) <= EDGE_KINDS
                and row["kinds"] == sorted(row["kinds"]) and len(set(row["kinds"])) == len(row["kinds"])):
            problems.append(f"{name}: kinds {row['kinds']!r} isn't a sorted JSON array of edge kinds")
        if row["targetClass"] not in TARGET_CLASSES | {None}:
            problems.append(f"{name}: targetClass {row['targetClass']!r}")
        if row["aliasOnly"] and not row["references"]:
            problems.append(f"{name}: aliasOnly with {row['references']!r} references (design 2.4)")
        if (row["file"] is None) != (row["line"] is None):
            problems.append(f"{name}: file {row['file']!r} with line {row['line']!r}")
    verdict.result("the stored rows are well formed (ordinals of this snapshot, kinds, targetClass, aliasOnly "
                   "only with references, file and line together)", not problems,
                   f"{len(stored)} rows" if not problems else f"{len(problems)} problems")
    verdict.listing(problems)
    theirs = block.get("typeEdges") or []
    allowed = set(EDGE_COLUMNS) | {"from", "to", "fromOrdinal", "toOrdinal"}
    differences = []
    by_pair = {}
    listed = []
    for item in theirs:
        if isinstance(item.get("from"), dict) and isinstance(item.get("to"), dict):
            pair = (scan_identity(item["from"]), scan_identity(item["to"]))
        else:
            pair = (identity_of.get(item.get("fromOrdinal")), identity_of.get(item.get("toOrdinal")))
        listed.append(pair)
        if pair in by_pair:
            differences.append(f"{pair}: listed twice in the scan JSON")
        by_pair[pair] = item
        differences += [f"{pair}: key {key!r} isn't a syntaxTypeEdge column (choice 11)" for key in sorted(item)
                        if key not in allowed]
    for pair in sorted(set(stored) | set(by_pair), key=lambda pair: tuple(str(part) for part in pair)):
        name = " -> ".join(identity_text(part) if part else str(part) for part in pair)
        if pair not in stored or pair not in by_pair:
            differences.append(f"{name}: {'stored' if pair in stored else 'scan JSON'} only")
            continue
        differences += [f"{name}: {column} stored {stored[pair][column]!r}, scan JSON {by_pair[pair].get(column)!r}"
                        for column in EDGE_COLUMNS if stored[pair][column] != normalized(column, by_pair[pair].get(column))]
    verdict.result("every edge and every column equal the scan JSON's", not differences,
                   f"{len(stored)} edges" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    known = all(part in ordinal_of for pair in listed for part in pair)
    verdict.result("the scan JSON lists the edges by (from ordinal, to ordinal) (reading 16)", known and listed == sorted(
        listed, key=lambda pair: (ordinal_of[pair[0]], ordinal_of[pair[1]])), "" if known else "unknown endpoints")


def check_rows_cycles(verdict, block, rows, identity_of):
    verdict.section("syntaxCoupling.typeCycles rebuilt from syntaxType.cycle (design 2.4, 7.1)")
    members = defaultdict(list)
    for row in rows:
        if row["cycle"] is not None:
            members[row["cycle"]].append(identity_of[row["ordinal"]])
    numbers = sorted(members)
    problems = []
    if numbers != list(range(1, len(numbers) + 1)):
        problems.append(f"the stored cycle numbers aren't 1…n: {numbers}")
    problems += [f"cycle {number} has {len(members[number])} member" for number in numbers if len(members[number]) < 2]
    rebuilt = [{"number": number, "members": sorted(members[number])} for number in numbers]
    theirs = [{"number": item.get("number"), "members": [scan_identity(member) for member in item.get("members", [])]}
              for item in block.get("typeCycles") or []]
    extra = [f"cycle {item.get('number')}: key {key!r}" for item in block.get("typeCycles") or [] for key in item
             if key not in ("number", "members")]
    differences = [f"position {number}: scan JSON {theirs[number] if number < len(theirs) else None}, rebuilt "
                   f"{rebuilt[number] if number < len(rebuilt) else None}"
                   for number in range(max(len(theirs), len(rebuilt)))
                   if (theirs[number] if number < len(theirs) else None) != (
                       rebuilt[number] if number < len(rebuilt) else None)]
    verdict.result("the stored cycle numbers are 1…n with at least 2 members each", not problems, "; ".join(problems))
    verdict.result("typeCycles equal the cycles rebuilt from the rows (members in identity order)",
                   not differences and not extra, f"{len(rebuilt)} cycles" if not differences and not extra
                   else f"{len(differences) + len(extra)} differences")
    verdict.listing(extra + differences)


def check_rows_modules(verdict, scan, database, snapshot):
    verdict.section("syntaxModuleEdge and syntaxUnresolvedExtension (design 2.5, 7.1)")
    block = scan.get("syntaxCoupling") or {}
    stored = store_rows(database, "syntaxModuleEdge", snapshot)
    problems = [f"{row['fromModule']} -> {row['toModule']}: conditions {row['conditions']!r} isn't a JSON array "
                "sorted by NFC.precedes" for row in stored if not sorted_names(row["conditions"])]
    problems += [f"{row['fromModule']} -> {row['toModule']}: facts {row['facts']!r}, conditionalFacts "
                 f"{row['conditionalFacts']!r}, exportedFacts {row['exportedFacts']!r}, files {row['files']!r}"
                 for row in stored if not counts_fit(row)]
    verdict.result("the stored import pairs are well formed", not problems, "; ".join(problems[:3]))
    columns = ["fromModule", "toModule"] + MODULE_EDGE_COLUMNS
    rows_equal(verdict, "every import pair and its counts equal the scan JSON's moduleEdges",
               [{name: row[name] for name in columns} for row in stored], block.get("moduleEdges") or [],
               lambda item: (item.get("fromModule"), item.get("toModule")), columns,
               lambda item: (nfc_order(item.get("fromModule") or ""), nfc_order(item.get("toModule") or "")))
    stored = store_rows(database, "syntaxUnresolvedExtension", snapshot)
    rows_equal(verdict, "every unresolved extension equals the scan JSON's unresolvedExtensions",
               [{name: row[name] for name in UNRESOLVED_COLUMNS} for row in stored],
               block.get("unresolvedExtensions") or [], lambda item: tuple(item.get(name) for name in UNRESOLVED_COLUMNS),
               UNRESOLVED_COLUMNS, lambda item: unresolved_order({name: item.get(name) or "" for name in
                                                                    UNRESOLVED_COLUMNS}))


def counts_fit(row):
    """An import pair's counts (design 2.5): whole numbers, the conditional
    and exported facts among the facts, at least one fact, files at most
    the facts."""
    counts = [row[name] for name in ("facts", "conditionalFacts", "exportedFacts", "files")]
    if not all(isinstance(count, int) and not isinstance(count, bool) for count in counts):
        return False
    facts, conditional, exported, files = counts
    return facts >= 1 and 0 <= conditional <= facts and 0 <= exported <= facts and 1 <= files <= facts


def rows_equal(verdict, title, stored, theirs, key_of, columns, order_key, order_fails=False):
    """Stored rows against the scan JSON's list, by key, every column; the
    JSON list's order is noted (reading 25) or failed."""
    differences = []
    by_key = {}
    for item in theirs:
        key = key_of(item)
        if key in by_key:
            differences.append(f"{key}: listed twice in the scan JSON")
        by_key[key] = item
        differences += [f"{key}: key {name!r} isn't a column (choice 11)" for name in sorted(item) if name not in columns]
    stored_by_key = {}
    for row in stored:
        key = key_of(row)
        if key in stored_by_key:
            differences.append(f"{key}: stored twice")
        stored_by_key[key] = row
    for key in sorted(set(by_key) | set(stored_by_key), key=str):
        if key not in by_key or key not in stored_by_key:
            differences.append(f"{key}: {'stored' if key in stored_by_key else 'scan JSON'} only")
            continue
        differences += [f"{key}: {name} stored {stored_by_key[key][name]!r}, scan JSON {by_key[key].get(name)!r}"
                        for name in columns if stored_by_key[key][name] != by_key[key].get(name)
                        or type(stored_by_key[key][name]) is not type(by_key[key].get(name))]
    verdict.result(title, not differences, f"{len(stored)} rows" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    in_order = list(theirs) == sorted(theirs, key=order_key)
    if order_fails:
        verdict.result("the scan JSON lists them in the stated order", in_order, "")
    elif not in_order:
        verdict.info("note: the scan JSON doesn't list them in reading 25's order (the design states none)")


def flatten_coupling(value, path, out, undecided):
    """A roll-up's `coupling` group as rollupMetric rows (design 8.3):
    numbers by dotted path; nulls and booleans left out; an array of
    `{reason, count}` (lcom4Null) by reason (reading 41)."""
    if isinstance(value, dict):
        for key, item in value.items():
            flatten_coupling(item, f"{path}.{key}", out, undecided)
    elif isinstance(value, list):
        if all(isinstance(item, dict) and set(item) == {"reason", "count"} for item in value):
            for item in value:
                flatten_coupling(item["count"], f"{path}.{item['reason']}", out, undecided)
        else:
            undecided.append(f"{path}: an array the design doesn't say how to flatten")
    elif isinstance(value, bool) or value is None:
        return
    elif isinstance(value, (int, float)):
        out[path] = float(value)
    else:
        undecided.append(f"{path}: {value!r} isn't a number")


def check_rows_rollups(verdict, scan, database, snapshot):
    verdict.section("the coupling.* roll-up metrics (design 8.3)")
    mine = {}
    undecided = []
    for rollup in scan.get("rollups", []):
        values = {}
        flatten_coupling(rollup.get("coupling"), "coupling", values, undecided)
        for metric, value in values.items():
            mine[(rollup.get("scope"), rollup.get("name"), metric)] = (value, "swiftstats")
    stored = {(row[0], row[1], row[2]): (row[3], row[4]) for row in database.execute(
        "SELECT scope, name, metric, value, collector FROM rollupMetric WHERE snapshotId = ? AND metric LIKE 'coupling.%'",
        (snapshot,))}
    differences = [f"{' '.join(key)}: stored {stored.get(key)!r}, scan JSON {mine.get(key)!r} (value, collector)"
                   for key in sorted(set(stored) | set(mine)) if stored.get(key) != mine.get(key)]
    verdict.result("every coupling.* number of every roll-up is a rollupMetric row of collector swiftstats, and no "
                   "other coupling.* row is stored", not differences and not undecided,
                   f"{len(stored)} metrics" if not differences and not undecided
                   else f"{len(differences) + len(undecided)} differences")
    verdict.listing(undecided + differences)


def index_edges_rule(options):
    return any(isinstance(option, str) and option.startswith("edges: ") for option in options or [])


def type_edge_order(row):
    """Design 5.4's total row order: the list in code point order, owner
    rows ("0") before container rows ("1"), absent parts ''."""
    owner = row["fromContainer"] is None
    return ([row["toModule"], row["toTypePath"], row["toTypeFile"], row["toUsr"], "0" if owner else "1"]
            + [row[name] or "" for name in ("fromModule", "fromTypePath", "fromTypeFile", "fromUsr", "fromContainer")])


def check_rows_index_edges(verdict, scan, database, snapshot):
    """typeEdge and indexSystemModule against `index.typeEdges` and
    `.systemModules` (design 5.4, from step 6b). Before 6b, and whenever
    the index run's options hold no `edges:` rule, both are absent from
    the JSON and the tables hold no row of the snapshot (design 5.4,
    presence by the options, never by row counts)."""
    verdict.section("typeEdge and indexSystemModule against index.typeEdges and .systemModules (design 5.4)")
    collector = next((item for item in scan.get("collectors", []) if item.get("name") == "index"), None)
    json_rule = index_edges_rule((collector or {}).get("options"))
    row = database.execute("SELECT options FROM collectorRun WHERE snapshotId = ? AND name = 'index'",
                           (snapshot,)).fetchone()
    try:
        store_rule = index_edges_rule(json.loads(row[0])) if row else False
    except ValueError:
        store_rule = False
    verdict.result("the stored index options hold an edges: rule exactly when the scan JSON's do",
                   json_rule == store_rule, f"scan JSON {json_rule}, store {store_rule}")
    index = scan.get("index")
    expected = json_rule and index is not None
    edges = sorted(store_rows(database, "typeEdge", snapshot), key=lambda row: row["ordinal"])
    systems = store_rows(database, "indexSystemModule", snapshot)
    for name in ("typeEdges", "systemModules"):
        held = isinstance(index, dict) and name in index
        verdict.result(f"index.{name} is {'present' if expected else 'absent'} (the index run's options "
                       f"{'hold' if json_rule else 'hold no'} edges: rule)",
                       held == expected and (not held or isinstance(index[name], list)), "")
    if not expected:
        verdict.result("the snapshot holds no typeEdge or indexSystemModule row", not edges and not systems,
                       f"{len(edges)} typeEdge, {len(systems)} indexSystemModule")
        return
    problems = type_edge_problems(edges)
    verdict.result("the stored typeEdge rows are well formed (from parts or a container, masks without reserved "
                   "bits, 5.2's bit rules, unique pairs, ordinals in 5.4's order)", not problems,
                   f"{len(edges)} rows" if not problems else f"{len(problems)} problems")
    verdict.listing(problems)
    differences = []
    theirs = index.get("typeEdges") or []
    allowed = {"ordinal", "to", "from", "fromContainer", "mask", "file", "line", "column"}
    for number in range(max(len(edges), len(theirs))):
        row = edges[number] if number < len(edges) else None
        item = normalized_type_edge(theirs[number]) if number < len(theirs) else None
        if row is None or item is None:
            differences.append(f"position {number}: {'stored' if row is not None else 'scan JSON'} only")
            continue
        differences += [f"ordinal {row['ordinal']}: key {key!r} isn't a typeEdge column" for key in sorted(item)
                        if key not in allowed]
        owner = row["fromContainer"] is None
        mine = {
            "ordinal": row["ordinal"],
            "to": {"usr": row["toUsr"], "module": row["toModule"], "typePath": row["toTypePath"],
                   "typeFile": row["toTypeFile"]},
            "from": {"usr": row["fromUsr"], "module": row["fromModule"], "typePath": row["fromTypePath"],
                     "typeFile": row["fromTypeFile"]} if owner else None,
            "fromContainer": row["fromContainer"],
            "mask": mask_names(row["mask"]),
            "file": row["file"], "line": row["line"], "column": row["column"],
        }
        for key, value in mine.items():
            if item.get(key) != value:
                differences.append(f"ordinal {row['ordinal']}: {key} stored {value!r}, scan JSON {item.get(key)!r}")
    verdict.result("every typeEdge row equals index.typeEdges, in row order", not differences,
                   f"{len(edges)} rows" if not differences else f"{len(differences)} differences")
    verdict.listing(differences)
    rows_equal(verdict, "every indexSystemModule row equals index.systemModules",
               [{"module": row["module"], "systemModule": row["systemModule"]} for row in systems],
               index.get("systemModules") or [], lambda item: (item.get("module"), item.get("systemModule")),
               ["module", "systemModule"],
               lambda item: (nfc_order(item.get("module") or ""), nfc_order(item.get("systemModule") or "")), True)


def type_edge_problems(edges):
    """Design 5.2 and 5.4's rules for the stored typeEdge rows on their own."""
    problems = []
    pairs = set()
    for row in edges:
        name = f"ordinal {row['ordinal']}"
        owner = [row[part] for part in TYPE_EDGE_FROM]
        container = row["fromContainer"]
        if container is None and any(part is None for part in owner):
            problems.append(f"{name}: an owner row with a NULL from part")
        if container is not None and (any(part is not None for part in owner)
                                      or not container.startswith(CONTAINER_PREFIXES)):
            problems.append(f"{name}: container row {container!r} with from parts {owner}")
        if row["toTypeFile"] is None:
            problems.append(f"{name}: toTypeFile is NULL ('' when not file-scoped)")
        mask = row["mask"]
        if not isinstance(mask, int) or mask & ~NAMED_MASK:
            problems.append(f"{name}: mask {mask!r} has reserved bits (damaged, design 5.2)")
            continue
        if container is not None and mask & ((1 << 3) | (1 << 4)):
            problems.append(f"{name}: a container row with a placement bit")
        if mask & (1 << 5) and mask & 1:
            problems.append(f"{name}: nested and edge together")
        if mask & SITE_BITS and not mask & (1 << 9):
            problems.append(f"{name}: a site bit without typeMention")
        pair = (row["toUsr"], row["fromUsr"], container)
        if pair in pairs:
            problems.append(f"{name}: the pair {pair} is stored twice")
        pairs.add(pair)
    ordinals = [row["ordinal"] for row in edges]
    base = ordinals[0] if ordinals else 0
    if ordinals != list(range(base, base + len(ordinals))) or base not in (0, 1):
        problems.append(f"the ordinals aren't consecutive from 0 or 1: {ordinals[:5]}…")
    if [type_edge_order(row) for row in edges] != sorted(type_edge_order(row) for row in edges):
        problems.append("the ordinals don't follow design 5.4's order")
    return problems


def tally_rows(verdict, database, snapshot, present):
    verdict.section("tally (information)")
    for table in SYNTAX_TABLES + INDEX_EDGE_TABLES:
        if table in present:
            count = database.execute(f'SELECT count(*) FROM "{table}" WHERE snapshotId = ?', (snapshot,)).fetchone()[0]
            verdict.info(f"{count:>7}  {table} rows")
    if "function" in present:
        for status, count in database.execute("SELECT couplingStatus, count(*) FROM function WHERE snapshotId = ? "
                                              "GROUP BY couplingStatus ORDER BY couplingStatus", (snapshot,)):
            verdict.info(f"{count:>7}  function rows with couplingStatus {status}")
    for (count,) in database.execute("SELECT count(*) FROM rollupMetric WHERE snapshotId = ? AND metric LIKE "
                                     "'coupling.%'", (snapshot,)):
        verdict.info(f"{count:>7}  coupling.* roll-up metrics")
    row = database.execute("SELECT uncompressedLength, length(data) FROM report WHERE snapshotId = ?",
                           (snapshot,)).fetchone()
    if row:
        verdict.info(f"stored report: {row[0]:,} bytes, {row[1]:,} compressed (design 7.5 asks step 5 to record them)")


def mode_rows(args):
    scan = read_json(args.scan, "scan JSON")
    if not os.path.isfile(args.store):
        fail(f"no store at {args.store}")
    try:
        database = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
    except sqlite3.Error as error:
        fail(f"the store {args.store} doesn't open: {error}")
    verdict = Verdict(args.all)
    print(f"coupling-check rows: {scan.get('package')} ({len(scan.get('records', []))} records), store {args.store}")
    try:
        present = check_rows_schema(verdict, database)
        snapshot = pick_snapshot(verdict, database, scan, args.snapshot)
        if snapshot is not None:
            check_rows_presence(verdict, database, scan, snapshot, present)
            check_rows_report(verdict, database, scan, snapshot)
            if "function" in present:
                check_rows_functions(verdict, scan, database, snapshot)
            if {"syntaxType", "syntaxTypeEdge"} <= present:
                check_rows_types(verdict, scan, database, snapshot)
            if {"syntaxModuleEdge", "syntaxUnresolvedExtension"} <= present:
                check_rows_modules(verdict, scan, database, snapshot)
            check_rows_rollups(verdict, scan, database, snapshot)
            if set(INDEX_EDGE_TABLES) <= present:
                check_rows_index_edges(verdict, scan, database, snapshot)
            tally_rows(verdict, database, snapshot, present)
    except sqlite3.Error as error:
        verdict.result("the store reads", False, str(error))
    finally:
        database.close()
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: rows")
    return 1 if verdict.failed else 0


# --------------------------------------------------------------------------
# Step 6b: the edges mode (design 5.1-5.5 with errata E6 and E7, 10.2-10.3)
#
# Inputs the edges mode trusts: the index store, read through
# Scripts/index-check.py's own ctypes reader (`UnitReader`, `UsrJoin`) and
# its reimplementation of M7's reference graph (`Coupling`, check u7), which
# decides M7's containers, owners, nesting, referrer sets and edges (design
# 5.1: "M7b keeps every one of those decisions"); the package's own
# describe (or --describe); the clone's bytes, parsed by the probe's `sites`
# mode for the site classes (5.3); from the scan JSON, what u7 reads (each
# record's key, file, range, kind, module, parentKey and accessorKind; each
# type record's name, kind, module, file, range and isLocal; `files` with
# their hashes; the targets' types) and, only as the values being checked,
# `index.types`, `index.typeEdges`, `index.systemModules`, the index
# collector's options and the warnings. Type identities' `typeFile` comes
# from index-check's own file-scope rule, never from SwiftStats. Readings
# where the design's words leave a choice are in m7b-notes/m7b-06b-checker.md
# and marked "Reading <n>" below (54 onwards).

# Design 5.5: the `edges:` option's text, verbatim (reading 54).
EDGES_RULE = ("v1: every non-test referrer of a production type by USR, with the OR of: edge, same or other "
              "target, owner or foreign target, nested, implicit, type mention (qualifier, signature, extension "
              "head, plain site, from SwiftStats' parse), enum case member, other member; and each target's "
              "system-module dependencies")
MASK_BIT = {name: 1 << bit for bit, name in MASK_BITS}
# Design 5.3's site classes as the probe's `sites` mode spells them.
SITE_MASK = {"qualifier": MASK_BIT["siteQualifier"], "signature": MASK_BIT["siteSignature"],
             "extensionHead": MASK_BIT["siteExtensionHead"], "plain": MASK_BIT["sitePlain"]}
# libIndexStore numbers (indexstore_functions.h): the implicit role, and the
# enum constant and constructor symbol kinds (design 5.2 bit 8 and 14; 5.3).
INDEX_ROLE_IMPLICIT = 1 << 8
INDEX_KIND_ENUM_CONSTANT = 15
INDEX_KIND_CONSTRUCTOR = 22
# Design 5.1's warning, on no file and led by `index: ` so a carry keeps it.
NOT_FOUND_TEXT = ("index: {count} type mentions had no token at their position in SwiftStats' parse; their site "
                  "class is plain")
NOT_FOUND_PATTERN = re.compile(r"^index: \d+ type mentions had no token at their position")
TYPE_EDGE_KEYS = ["ordinal", "to", "from", "fromContainer", "mask", "file", "line", "column"]


def load_index_check():
    """Scripts/index-check.py beside this script, loaded as a module (as
    the research's compare/index_extract.py does), without bytecode."""
    import importlib.util
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index-check.py")
    if not os.path.isfile(path):
        fail(f"edges needs {path}")
    spec = importlib.util.spec_from_file_location("swiftstats_index_check", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def edge_reader(index_check):
    """index-check's `Coupling`, with each reference's container computed
    once: u7's pass computes it, and the evidence pass below reuses it."""

    class EdgeReader(index_check.Coupling):
        def container(self, path, occurrence):
            cache = self.__dict__.setdefault("_containers", {})
            key = (path, id(occurrence))
            found = cache.get(key)
            if found is None:
                found = super().container(path, occurrence)
                cache[key] = found
            return found

    return EdgeReader


def container_description(identity):
    """Design 5.1's spelling of a container referrer."""
    kind = identity[0]
    if kind == "type":
        return "type:" + "|".join(identity[1:])
    return f"{kind}:{identity[1]}"


def identity_parts(identity):
    module, type_path, type_file = identity
    return {"module": module, "typePath": type_path, "typeFile": type_file}


def type_edge_item_order(item):
    """Design 5.4's total order over a typeEdges item (code point order;
    owner rows "0" before container rows "1"; absent parts '')."""
    to = item["to"]
    origin = item.get("from")
    return ([to["module"], to["typePath"], to["typeFile"], to["usr"], "0" if origin else "1"]
            + ([origin["module"], origin["typePath"], origin["typeFile"], origin["usr"]] if origin else ["", "", "", ""])
            + [item.get("fromContainer") or ""])


def type_edge_item_key(item):
    origin = item.get("from")
    return (item["to"]["usr"], origin["usr"] if origin else None, item.get("fromContainer"))


def normalized_type_edge(item):
    """A typeEdges item read as reading 55 does: a nullable field that is
    absent is null, and an endpoint's absent `typeFile` is '' (M7's
    `index.types` spelling). Other keys are kept, so an extra one shows."""
    if not isinstance(item, dict) or not isinstance(item.get("to"), dict):
        return item
    out = dict(item)
    for name in ("from", "fromContainer", "file", "line", "column"):
        out.setdefault(name, None)
    for name in ("to", "from"):
        if isinstance(out[name], dict):
            out[name] = dict(out[name])
            out[name].setdefault("typeFile", "")
    return out


class EdgeModel:
    """Design 5.1-5.4 re-derived over index-check's read."""

    def __init__(self, coupling):
        self.coupling = coupling
        self.pairs = {}                    # (referrer, usr) -> evidence
        self.mentions = defaultdict(set)   # path -> {(line, column, name)}
        self.mention_usrs = defaultdict(set)  # (path, line, column, name) -> {usr}
        self.notes = Counter()
        self.derive()
        self.system_modules = self.derive_system_modules()
        self.sites = {}
        self.not_found = []

    def derive(self):
        """Every counted reference of M7's non-test fan-in branch (design
        5.1): a production type, a container outside test targets, and an
        owner that isn't the type itself (u7's `references`, line for line);
        the referrer is the owner type, else the container. Readings 56-58."""
        coupling = self.coupling
        for path, occurrence in coupling.reference_list:
            usr = occurrence["usr"]
            identity, _, target, owner, _ = coupling.container(path, occurrence)
            referenced = usr if usr in coupling.types else coupling.owner(usr)
            if referenced is None:
                continue
            entry = coupling.types[referenced]
            if not entry["production"]:
                continue
            if target and coupling.is_test_target(target):
                continue
            if owner == referenced:
                continue
            referrer = ("type", owner) if owner is not None else identity
            mask = MASK_BIT["sameTarget"] if target == entry["identity"][0] else MASK_BIT["otherTarget"]
            if owner is not None:
                owner_entry = coupling.types[owner]
                mask |= MASK_BIT["ownerTarget"] if target == owner_entry["identity"][0] else MASK_BIT["foreignTarget"]
                if coupling.nested(owner, referenced):
                    mask |= MASK_BIT["nested"]
                elif owner_entry["production"]:
                    mask |= MASK_BIT["edge"]
            mention = None
            if occurrence["roles"] & INDEX_ROLE_IMPLICIT:
                mask |= MASK_BIT["implicit"]
            elif usr == referenced:
                mask |= MASK_BIT["typeMention"]
                mention = (path, occurrence["line"], occurrence["column"], occurrence["name"])
            elif occurrence["kind"] == INDEX_KIND_ENUM_CONSTANT:
                mask |= MASK_BIT["memberCase"]
            else:
                mask |= MASK_BIT["member"]
            evidence = self.pairs.get((referrer, referenced))
            if evidence is None:
                evidence = {"mask": 0, "first": None, "mentions": set()}
                self.pairs[(referrer, referenced)] = evidence
            evidence["mask"] |= mask
            position = (path, occurrence["line"], occurrence["column"])
            if evidence["first"] is None or position < evidence["first"]:
                evidence["first"] = position
            if mention is not None:
                evidence["mentions"].add(mention)
                self.mentions[path].add(mention[1:])
                self.mention_usrs[mention].add(usr)
            self.notes["counted references"] += 1

    def derive_system_modules(self):
        """Design 5.4: per target, the distinct module of every unit
        dependency with isSystem, over the units M7's module edges read
        (u7's `edges`: read units whose module is a package target and whose
        main file is in the package). Reading 59."""
        coupling = self.coupling
        found = set()
        for unit in coupling.join.read_units:
            target = coupling.described.by_module.get(unit["module"])
            relative = coupling.package.relative(unit["mainFile"], target and target["name"])
            if target is None or relative is None:
                continue
            for dependency in unit.get("moduleDependencies", []):
                if dependency.get("isSystem"):
                    found.add((target["name"], dependency["module"]))
        return [{"module": module, "systemModule": system} for module, system in
                sorted(found, key=lambda pair: (nfc_order(pair[0]), nfc_order(pair[1])))]

    def qualifying_positions(self, path):
        """Design 5.3 step 2: where the file holds an occurrence (any role)
        whose USR is a package type, or a constructor whose owner (u7's
        `owner`: the childOf chain, or an extension's extended type) is one
        (reading 60)."""
        coupling = self.coupling
        found = set()
        for occurrence in coupling.join.occurrences_by_file.get(path, []):
            usr = occurrence["usr"]
            if usr in coupling.types or (occurrence["kind"] == INDEX_KIND_CONSTRUCTOR
                                         and coupling.owner(usr) in coupling.types):
                found.add((occurrence["line"], occurrence["column"]))
        return found

    def sites_request(self):
        return {
            "root": self.coupling.package.root,
            "files": [{"path": path,
                       "mentions": [{"line": line, "column": column, "name": name}
                                    for line, column, name in sorted(self.mentions[path])],
                       "qualifiers": [{"line": line, "column": column}
                                      for line, column in sorted(self.qualifying_positions(path))]}
                      for path in sorted(self.mentions)],
        }

    def apply_sites(self, answers):
        """Each mention's site bit from the probe; a mention with no token
        is plain and counted (design 5.1, 5.3 step 1; reading 66). Returns
        problems with the answer itself."""
        problems = []
        for file in answers.get("files", []):
            for answer in file.get("sites", []):
                mention = answer.get("mention") or {}
                key = (file.get("path"), mention.get("line"), mention.get("column"), mention.get("name"))
                site = answer.get("site")
                if site is not None and site not in SITE_MASK:
                    problems.append(f"{key}: unknown site {site!r}")
                self.sites[key] = site
        asked = {(path,) + mention for path, mentions in self.mentions.items() for mention in mentions}
        missing = sorted(asked - set(self.sites))
        problems += [f"{key}: the probe gave no answer" for key in missing]
        not_found = set()
        for evidence in self.pairs.values():
            for mention in evidence["mentions"]:
                site = self.sites.get(mention)
                evidence["mask"] |= SITE_MASK.get(site, SITE_MASK["plain"])
                if site is None:
                    for usr in self.mention_usrs[mention]:
                        not_found.add(mention[:3] + (usr,))
        self.not_found = sorted(not_found)
        return problems

    def items(self, base):
        """The typeEdges items (design 5.4's JSON shape), in row order,
        ordinals from `base`."""
        coupling = self.coupling
        items = []
        for (referrer, usr), evidence in self.pairs.items():
            to = dict(usr=usr, **identity_parts(coupling.types[usr]["identity"]))
            if referrer[0] == "type" and len(referrer) == 2:
                origin = dict(usr=referrer[1], **identity_parts(coupling.types[referrer[1]]["identity"]))
                container = None
            else:
                origin = None
                container = container_description(referrer)
            path, line, column = evidence["first"]
            items.append({"to": to, "from": origin, "fromContainer": container,
                          "mask": mask_names(evidence["mask"]), "file": path, "line": line, "column": column})
        items.sort(key=type_edge_item_order)
        for number, item in enumerate(items):
            item["ordinal"] = base + number
        return items

    def site_counts(self):
        counts = Counter()
        for site in self.sites.values():
            counts[site or "not found"] += 1
        return counts


def run_sites_probe(args, request):
    """The probe's `sites` answers: read from --sites-json, or made by
    running `<probe> sites`."""
    if args.sites_json:
        return read_json(args.sites_json, "sites answers")
    if not args.probe:
        fail("edges needs --probe <coupling-probe binary> (or --sites-json)")
    with tempfile.TemporaryDirectory(prefix="coupling-check-sites-") as scratch:
        asked = os.path.join(scratch, "positions.json")
        out = os.path.join(scratch, "sites.json")
        with open(asked, "w", encoding="utf-8") as handle:
            json.dump(request, handle, ensure_ascii=False)
        completed = subprocess.run([args.probe, "sites", asked, "--output", out], capture_output=True, text=True)
        if completed.returncode != 0:
            fail(f"the probe's sites mode failed (exit {completed.returncode}): {completed.stderr.strip()}")
        if args.keep_sites_json:
            with open(out, encoding="utf-8") as source, open(args.keep_sites_json, "w", encoding="utf-8") as target:
                target.write(source.read())
        return read_json(out, "sites answers")


def edges_package(args, index_check):
    """index-check's package, describe, read and join, as its `usr` mode
    makes them (u1-u7's inputs), and u7's graph."""
    namespace = argparse.Namespace(
        package=args.clone, scan=args.scan, root_spelling=args.root_spelling, build_spelling=args.build_spelling,
        spelling=args.spelling, reader=args.reader, index_store=args.index_store, library=args.library)
    try:
        package = index_check.UsrPackage(namespace)
    except (OSError, ValueError, index_check.ReadError) as error:
        fail(str(error))
    resource = None
    if (namespace.reader is None and namespace.library is None) or args.describe is None:
        resource = index_check.toolchain_of(package.root, args.swift)
    if namespace.library is None and namespace.reader is None:
        namespace.library = os.path.join(os.path.dirname(resource), "libIndexStore.dylib")
    if args.describe:
        describe = read_json(args.describe, "describe JSON")
    else:
        describe = index_check.run_describe(package.root,
                                            os.path.join(os.path.dirname(os.path.dirname(resource)), "bin", "swift"))
    described_path = describe.get("path")
    if not isinstance(described_path, str) or index_check.real_path(
            package.spellings.restore(described_path), "describe's path") != package.root:
        fail(f"the describe JSON describes {described_path!r}, not {package.root}")
    described = index_check.Described(describe, package)
    log_path = os.path.join(package.scratch, index_check.BUILD_LOG)
    log_text = open(log_path, encoding="utf-8", errors="replace").read() if os.path.isfile(log_path) else None
    try:
        reader = index_check.UnitReader(package, namespace)
        try:
            join = index_check.UsrJoin(package, described, reader, log_text)
        finally:
            reader.close()
    except index_check.ReadError as error:
        fail(str(error))
    coupling = edge_reader(index_check)(join, None, "enclosing", "package")
    return package, coupling, (namespace.reader or reader.store_path)


def item_differences(theirs, mine, what):
    """Field-by-field differences between two typeEdges lists, matched by
    (toUsr, fromUsr, fromContainer), then their orders."""
    differences = []
    theirs = [normalized_type_edge(item) for item in theirs]
    theirs_by = {}
    for item in theirs:
        key = type_edge_item_key(item) if isinstance(item, dict) and isinstance(item.get("to"), dict) else None
        if key is None:
            differences.append(f"{what}: an item that isn't a typeEdges item: {item!r}"[:300])
            continue
        if key in theirs_by:
            differences.append(f"{what}: the pair {key} is listed twice")
        theirs_by[key] = item
    mine_by = {type_edge_item_key(item): item for item in mine}
    for key in sorted(set(mine_by) - set(theirs_by), key=str):
        item = mine_by[key]
        differences.append(f"{what} lacks {describe_edge(item)} [{' '.join(item['mask'])}] "
                           f"@ {item['file']}:{item['line']}:{item['column']}")
    for key in sorted(set(theirs_by) - set(mine_by), key=str):
        differences.append(f"{what} has an extra row {describe_edge(theirs_by[key])}")
    for key in sorted(set(mine_by) & set(theirs_by), key=str):
        item, other = mine_by[key], theirs_by[key]
        for name in sorted(set(item) | set(other)):
            if name not in TYPE_EDGE_KEYS:
                differences.append(f"{what}: {describe_edge(item)}: key {name!r} isn't a typeEdges field")
            elif item.get(name) != other.get(name):
                differences.append(f"{what}: {describe_edge(item)}: {name} mine {item.get(name)!r}, "
                                   f"theirs {other.get(name)!r}")
    if not differences and [type_edge_item_key(item) for item in theirs] != [type_edge_item_key(item) for item in mine]:
        differences.append(f"{what}: the rows are in another order than design 5.4's")
    return differences


def describe_edge(item):
    to = item["to"]
    origin = item.get("from")
    source = (f"{origin['module']}::{origin['typePath']}{' (' + origin['typeFile'] + ')' if origin['typeFile'] else ''}"
              f" [{origin['usr']}]" if origin else item.get("fromContainer"))
    return (f"{source} -> {to['module']}::{to['typePath']}{' (' + to['typeFile'] + ')' if to['typeFile'] else ''} "
            f"[{to['usr']}]")


def stored_type_edges(database, snapshot):
    """The snapshot's typeEdge rows in the typeEdges JSON shape, by ordinal."""
    items = []
    for row in sorted(store_rows(database, "typeEdge", snapshot), key=lambda row: row["ordinal"]):
        owner = row["fromContainer"] is None
        items.append({
            "ordinal": row["ordinal"],
            "to": {"usr": row["toUsr"], "module": row["toModule"], "typePath": row["toTypePath"],
                   "typeFile": row["toTypeFile"]},
            "from": {"usr": row["fromUsr"], "module": row["fromModule"], "typePath": row["fromTypePath"],
                     "typeFile": row["fromTypeFile"]} if owner else None,
            "fromContainer": row["fromContainer"],
            "mask": mask_names(row["mask"]) if isinstance(row["mask"], int) else row["mask"],
            "file": row["file"], "line": row["line"], "column": row["column"],
        })
    return items


def invariant_problems(index_check, items, types):
    """Design 5.1's per-USR invariants: each `typeIndex` row's referrer
    counts are its rows with sameTarget and otherTarget, and M7's cycles
    over the edge rows' (fromUsr, toUsr) pairs give its cycle (numbered as
    u7 numbers them: largest first, then by first member identity, members
    by identity). Reading 67."""
    problems = []
    items = [normalized_type_edge(item) for item in items]
    by_usr = {}
    for row in types:
        identity = (row.get("module"), row.get("typePath"), row.get("typeFile") or "")
        by_usr[row.get("usr")] = (identity, row)
    same, other = Counter(), Counter()
    graph = defaultdict(set)
    for item in items:
        usr = item["to"]["usr"]
        if usr not in by_usr:
            problems.append(f"{describe_edge(item)}: its type has no typeIndex row")
            continue
        if "sameTarget" in item["mask"]:
            same[usr] += 1
        if "otherTarget" in item["mask"]:
            other[usr] += 1
        if "edge" in item["mask"]:
            origin = item.get("from")
            if origin is None or origin["usr"] not in by_usr:
                problems.append(f"{describe_edge(item)}: an edge row whose source isn't a typeIndex type")
                continue
            graph[origin["usr"]].add(usr)
    nodes = sorted(by_usr, key=lambda usr: (by_usr[usr][0], usr))
    components = [component for component in index_check.tarjan(nodes, graph) if len(component) >= 2]
    ordered = sorted((sorted(by_usr[usr][0] for usr in component) for component in components),
                     key=lambda members: (-len(members), members[0]))
    cycle_of = {identity: number for number, members in enumerate(ordered, start=1) for identity in members}
    for usr in nodes:
        identity, row = by_usr[usr]
        name = f"{identity[0]}::{identity[1]}{' (' + identity[2] + ')' if identity[2] else ''} [{usr}]"
        if row.get("referrersSameModule") != same[usr]:
            problems.append(f"{name}: referrersSameModule {row.get('referrersSameModule')}, rows with sameTarget "
                            f"{same[usr]}")
        if row.get("referrersOtherModules") != other[usr]:
            problems.append(f"{name}: referrersOtherModules {row.get('referrersOtherModules')}, rows with "
                            f"otherTarget {other[usr]}")
        if row.get("cycle") != cycle_of.get(identity):
            problems.append(f"{name}: cycle {row.get('cycle')}, the edge rows give {cycle_of.get(identity)}")
    return problems, len(ordered)


def check_edges_presence(verdict, scan, own_only):
    """Design 5.4-5.5: the option, and the two lists present exactly when
    the index run's options hold it. Returns whether they are expected."""
    verdict.section("the edges: option and the lists' presence (design 5.4, 5.5)")
    collector = next((item for item in scan.get("collectors", []) if item.get("name") == "index"), None)
    verdict.result("the index collector ran", bool(collector) and collector.get("state") == "ran",
                   f"state {(collector or {}).get('state')!r}")
    options = (collector or {}).get("options") or []
    edges_options = [option for option in options if isinstance(option, str) and option.startswith("edges: ")]
    held = bool(edges_options)
    index = scan.get("index") if isinstance(scan.get("index"), dict) else {}
    if own_only:
        verdict.info(f"--own-only: the index options {'hold' if held else 'hold no'} edges: rule; the lists are "
                     f"{'present' if 'typeEdges' in index else 'absent'}; nothing is compared with them")
        return False
    verdict.result("the index options hold exactly one edges: option, design 5.5's text verbatim",
                   edges_options == ["edges: " + EDGES_RULE],
                   f"{len(edges_options)} edges: options" + ("" if edges_options == ["edges: " + EDGES_RULE] else
                                                             f": {edges_options[:1]!r}"))
    if held:
        position = options.index(edges_options[0])
        types_at = next((number for number, option in enumerate(options) if isinstance(option, str)
                         and option.startswith("types: ")), None)
        verdict.result("edges: comes right after types: (design 5.5: appended after types:)",
                       types_at is not None and position == types_at + 1,
                       f"types: at {types_at}, edges: at {position}")
    for name in ("typeEdges", "systemModules"):
        verdict.result(f"index.{name} is {'present' if held else 'absent'}, as the options say",
                       (name in index) == held and (not held or isinstance(index.get(name), list)), "")
    return held


def check_not_found(verdict, scan, model, compare):
    verdict.section("site lookups that failed (design 5.1, 5.3 step 1)")
    count = len(model.not_found)
    verdict.result("every type mention's token was found (T5, design 10.3: no not-found warning expected)",
                   count == 0, f"{count} not found")
    verdict.listing(f"{path}:{line}:{column} {usr}" for path, line, column, usr in model.not_found)
    if not compare:
        return
    found = [warning for warning in scan.get("warnings", [])
             if NOT_FOUND_PATTERN.match(str(warning.get("message", "")))]
    # Design 5.1: the warning is on no file, so the scan JSON leaves `file` out
    # (a warning on file "" would be one a carry drops).
    expected = [{"file": None, "message": NOT_FOUND_TEXT.format(count=count)}] if count else []
    shaped = [{"file": warning.get("file"), "message": warning.get("message")} for warning in found]
    verdict.result("the scan's not-found warning is exactly the one my count gives (none for 0)", shaped == expected,
                   f"scan {shaped!r}, expected {expected!r}" if shaped != expected else
                   ("none" if not count else "present"))


def tally_edges(verdict, model, items, cycles):
    verdict.section("tally (information)")
    owners = sum(1 for item in items if item["from"])
    verdict.info(f"{len(items):>7}  typeEdge rows ({owners} owner, {len(items) - owners} container)")
    for _, name in MASK_BITS:
        verdict.info(f"{sum(1 for item in items if name in item['mask']):>7}  rows with {name}")
    verdict.info(f"{model.notes['counted references']:>7}  counted references")
    for site, count in sorted(model.site_counts().items()):
        verdict.info(f"{count:>7}  type mentions classed {site}")
    verdict.info(f"{len(model.system_modules):>7}  system-module pairs")
    verdict.info(f"{cycles:>7}  cycles over the edge rows")


def mode_edges(args):
    scan = read_json(args.scan, "scan JSON")
    index_check = load_index_check()
    package, coupling, source = edges_package(args, index_check)
    model = EdgeModel(coupling)
    answers = run_sites_probe(args, model.sites_request())
    verdict = Verdict(args.all)
    print(f"coupling-check edges: {scan.get('package')}, index read from {source}, package {package.root}")

    verdict.section("inputs")
    verdict.result("no scanned file changed since the scan hashed it", not package.changed,
                   f"{len(package.changed)} changed")
    verdict.listing(sorted(package.changed))
    verdict.result("every type is placed on a type record (u7's placement)", not coupling.unplaced_types,
                   f"{len(coupling.unplaced_types)} unplaced")
    verdict.listing(coupling.unplaced_types)
    problems = model.apply_sites(answers)
    verdict.result("the probe answered every mention with a known site class", not problems,
                   f"{sum(len(m) for m in model.mentions.values())} mentions in {len(model.mentions)} files"
                   if not problems else f"{len(problems)} problems")
    verdict.listing(problems)
    unreadable = [file.get("path") for file in answers.get("files", []) if not file.get("readable")]
    verdict.result("every file with a mention read and parsed in the probe", not unreadable,
                   f"{len(unreadable)} didn't")
    verdict.listing(unreadable)

    expected = check_edges_presence(verdict, scan, args.own_only)
    index = scan.get("index") if isinstance(scan.get("index"), dict) else {}
    theirs = index.get("typeEdges") if expected and isinstance(index.get("typeEdges"), list) else None
    base = 0
    if theirs and isinstance(theirs[0], dict) and theirs[0].get("ordinal") in (0, 1):
        base = theirs[0]["ordinal"]
    mine = model.items(base)

    database, snapshot = (open_store(verdict, scan, args) if args.store else (None, None))
    stored = stored_type_edges(database, snapshot) if database is not None and snapshot is not None else None
    if theirs is None and stored:
        base = stored[0]["ordinal"] if stored[0]["ordinal"] in (0, 1) else 0
        mine = model.items(base)

    verdict.section("typeEdge rows re-derived from the index (design 5.1-5.4)")
    verdict.info(f"ordinals from {base}")
    if theirs is not None:
        differences = item_differences(theirs, mine, "scan JSON index.typeEdges")
        verdict.result("index.typeEdges equals my rows, item for item, field for field, in row order",
                       not differences, f"{len(mine)} rows" if not differences else f"{len(differences)} differences")
        verdict.listing(differences)
        if expected:
            theirs_systems = index.get("systemModules")
            verdict.result("index.systemModules equals my system-module pairs, in their order (5.4)",
                           theirs_systems == model.system_modules,
                           f"{len(model.system_modules)} pairs" if theirs_systems == model.system_modules else
                           f"scan {len(theirs_systems or [])}, mine {len(model.system_modules)}")
            if theirs_systems != model.system_modules:
                mine_set = {(p["module"], p["systemModule"]) for p in model.system_modules}
                theirs_set = {(p.get("module"), p.get("systemModule")) for p in theirs_systems or []
                              if isinstance(p, dict)}
                verdict.listing([f"scan lacks {pair}" for pair in sorted(mine_set - theirs_set)]
                                + [f"scan has extra {pair}" for pair in sorted(theirs_set - mine_set, key=str)]
                                + (["same pairs, another order"] if mine_set == theirs_set else []))
    elif not args.own_only:
        verdict.result("index.typeEdges is in the scan JSON to compare", False, "absent")
    if database is not None and snapshot is not None:
        if args.own_only and not stored:
            verdict.info("--own-only: the store holds no typeEdge row; not compared")
        else:
            differences = item_differences(stored, mine, "stored typeEdge")
            verdict.result("the stored typeEdge rows equal my rows (columns, ordinals, order)", not differences,
                           f"{len(mine)} rows" if not differences else f"{len(differences)} differences")
            verdict.listing(differences)
            systems = sorted(({"module": row["module"], "systemModule": row["systemModule"]}
                              for row in store_rows(database, "indexSystemModule", snapshot)),
                             key=lambda pair: (nfc_order(pair["module"]), nfc_order(pair["systemModule"])))
            verdict.result("the stored indexSystemModule rows equal my system-module pairs", systems ==
                           model.system_modules, f"store {len(systems)}, mine {len(model.system_modules)}")
        database.close()

    verdict.section("design 5.1's per-USR invariants against typeIndex")
    types = index.get("types") or []
    problems, cycles = invariant_problems(index_check, mine, types)
    verdict.result("my rows give every typeIndex row its referrer counts and cycle", not problems,
                   f"{len(types)} typeIndex rows" if not problems else f"{len(problems)} problems")
    verdict.listing(problems)
    if theirs is not None:
        problems, _ = invariant_problems(index_check, theirs, types)
        verdict.result("the scan JSON's own index.typeEdges give every typeIndex row its referrer counts and cycle",
                       not problems, f"{len(types)} typeIndex rows" if not problems else f"{len(problems)} problems")
        verdict.listing(problems)

    check_not_found(verdict, scan, model, expected)
    tally_edges(verdict, model, mine, cycles)
    if args.write_rows:
        with open(args.write_rows, "w", encoding="utf-8") as handle:
            json.dump({"typeEdges": mine, "systemModules": model.system_modules,
                       "notFound": [list(entry) for entry in model.not_found],
                       "sites": dict(sorted(model.site_counts().items()))},
                      handle, indent=1, sort_keys=True, ensure_ascii=False)
            handle.write("\n")
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: edges")
    return 1 if verdict.failed else 0



# --------------------------------------------------------------------------
# Modes


def mode_syntax(args):
    scan = read_json(args.scan, "scan JSON")
    probe = run_probe(args, scan)
    verdict = Verdict(args.all)
    print(f"coupling-check syntax: {scan.get('package')} ({len(scan.get('records', []))} records, "
          f"{len(scan.get('types', []))} type records), probe over {args.clone}")
    check_inputs(verdict, scan, probe)
    join = Join(scan, probe)
    check_join(verdict, join)
    expectation = Expectation(join)
    check_coupling(verdict, join, expectation)
    check_warnings(verdict, scan, expectation)
    model = TypeModel(scan, probe, join, Sources(args.clone))
    check_undecided(verdict, model)
    check_syntax_coupling(verdict, scan, model)
    compare_rollups(verdict, scan, model)
    compare_type_warnings(verdict, scan, model)
    if args.store:
        database, snapshot = open_store(verdict, scan, args)
        if snapshot is not None:
            check_store(verdict, expectation, database, snapshot)
            check_store_syntax(verdict, model, database, snapshot)
    tally(verdict, join, expectation)
    tally_types(verdict, model)
    if args.write_expected:
        write_expected(args.write_expected, model, expectation)
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: syntax")
    return 1 if verdict.failed else 0


def write_expected(path, model, expectation):
    """The re-derived values in the JSON shape the checker reads (reading
    16): for comparing by hand, never as an exception list."""
    expected = {
        "syntaxCoupling": model.expected_json(),
        "moduleRollups": {name: model.module_values[name] for name in sorted(model.module_values)},
        "recordCoupling": {key: expectation.coupling[key] for key in sorted(expectation.coupling)},
        "typeWarnings": sorted(prefix + ("" if suffix is None else "…" + suffix)
                               for prefix, suffix in model.warnings),
    }
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(expected, handle, indent=1, sort_keys=True, ensure_ascii=False)
        handle.write("\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    modes = parser.add_subparsers(dest="mode", required=True)
    syntax = modes.add_parser("syntax", help="re-derive every stored syntax value (design 2)")
    syntax.add_argument("clone", help="the scanned package's root")
    syntax.add_argument("scan", help="the scan JSON (`scan --format json`)")
    syntax.add_argument("--probe", help="the coupling-probe binary, run in place beside its bundle")
    syntax.add_argument("--probe-json", help="a probe output to read instead of running the probe")
    syntax.add_argument("--keep-probe-json", help="also write the probe's output here")
    syntax.add_argument("--table", help="a PlatformTable.json for the probe (default: its bundle)")
    syntax.add_argument("--store", help="the store the scan saved into (v7 columns and tables, from step 5)")
    syntax.add_argument("--snapshot", type=int, help="the snapshot id (default: the package's latest)")
    syntax.add_argument("--all", action="store_true", help="list every difference")
    syntax.add_argument("--write-expected", help="also write the re-derived values here, as JSON")
    rows = modes.add_parser("rows", help="check that the snapshot's v7 rows equal the scan JSON (design 7)")
    rows.add_argument("scan", help="the scan JSON of the scan that saved --store's snapshot")
    rows.add_argument("--store", required=True, help="the store the scan saved into (opened read-only)")
    rows.add_argument("--snapshot", type=int, help="the snapshot id (default: the package's latest)")
    rows.add_argument("--all", action="store_true", help="list every difference")
    edges = modes.add_parser("edges", help="re-derive every typeEdge and indexSystemModule row from the index "
                                           "(design 5)")
    edges.add_argument("clone", help="the scanned package's root (its .swiftstats/index-build holds the store)")
    edges.add_argument("scan", help="the scan JSON (`scan --index --format json`)")
    edges.add_argument("--probe", help="the coupling-probe binary, for its sites mode")
    edges.add_argument("--sites-json", help="the probe's sites answers to read instead of running the probe")
    edges.add_argument("--keep-sites-json", help="also write the probe's sites answers here")
    edges.add_argument("--store", help="the store the scan saved into: its typeEdge and indexSystemModule rows")
    edges.add_argument("--snapshot", type=int, help="the snapshot id (default: the package's latest)")
    edges.add_argument("--swift", default="swift",
                       help="the swift asked for -print-target-info in <clone> (default: swift on PATH)")
    edges.add_argument("--library", help="libIndexStore.dylib (default: the package toolchain's)")
    edges.add_argument("--describe", help="a describe JSON of <clone> instead of running describe")
    edges.add_argument("--index-store", help="the directory holding v5/units (default: <build>/out)")
    edges.add_argument("--reader", help="a recorded index-check `dump` JSON read instead of the store")
    edges.add_argument("--root-spelling", help="the package root as a recording spells it (e.g. @ROOT@)")
    edges.add_argument("--build-spelling", help="the build directory as a recording spells it (e.g. @BUILD@)")
    edges.add_argument("--spelling", action="append", metavar="TOKEN=PATH",
                       help="another recorded path prefix; repeatable")
    edges.add_argument("--write-rows", help="also write the re-derived rows here, as JSON")
    edges.add_argument("--own-only", action="store_true",
                       help="re-derive and check the invariants without comparing rows (a scan before step 6b)")
    edges.add_argument("--all", action="store_true", help="list every difference")
    for later, step in (("crosscheck", "7"), ("diff", "8a")):
        modes.add_parser(later, help=f"written in plan step {step}")
    args = parser.parse_args()
    if args.mode == "syntax":
        sys.exit(mode_syntax(args))
    if args.mode == "rows":
        sys.exit(mode_rows(args))
    if args.mode == "edges":
        sys.exit(mode_edges(args))
    fail(f"mode {args.mode} is written in a later plan step")


if __name__ == "__main__":
    main()
