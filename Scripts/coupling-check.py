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
        with `typeFile` from the probe's own file-scope facts, read
        along the record's path, so a type declared in an extension of its
        file's private type has one too), the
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
      Checks the v7 schema (user_version 7 or later, migration v7, the six tables'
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
      Step 6b (design 5.1-5.5, with 5.3's errata E6, E7 and E10): re-derives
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
      rows as JSON. Two containers whose descriptions are canonically equal
      are one referrer of a type, one row, spelled as the first by code
      points, as M7 has them; two symbols are told apart by their USRs' scalars.
  crosscheck <scan.json> [--store <store>] [--snapshot <id>]
             [--inputs store|json] [--write-items <file>] [--all]
      Step 7 (design 6.1-6.8, 9.1's errata, 10.3): re-derives every item
      and kind of the cross-check from design 6.8's inputs alone, with its
      own implementation of 6.2-6.3.1 (module pairs and values with the
      module-value arithmetic, type edges, caWithinModule referrers, cycles
      in overlap groups with the SCC check, test modules; the "not
      compared" reasons of 6.5), and compares the result with the scan
      JSON's `syntaxCoupling.crossCheck` item for item, field for field,
      in design 6.7's order, with `agreements`, `excluded`, `counts` and
      `countsBySide`. With --store the inputs are the snapshot's rows and
      its report blob's type records and targets (--inputs json reads the
      scan JSON instead), and the stored blob's crossCheck is compared too.
      Without --store they come from the scan JSON. --write-items writes
      the re-derived block as JSON. Also checks the block's shape (6.6) and
      that its counts tally its own items, and tallies the kinds with
      examples and every unclassified item. Step 11 adds the 27th listed
      kind, localTypePlacement (Docs/m7b-decisions.md, 2026-12-10;
      design 9.1 E5), and issue 40 the 28th, attributeName
      (Docs/m7b-decisions.md, 2026-12-16; design 6.3 E10).
  diff <store> <older> <newer> <diff.json> [--write-expected <file>] [--all]
      Step 8a (design 8.1-8.4, 10.3): re-derives from the two snapshots'
      rows (<older> and <newer> are snapshot ids, or commits naming one
      clean snapshot each) everything M7b adds to `swiftstats diff`'s JSON
      (<diff.json>, `diff --format json`), and compares: whether
      `swiftstats` compares (PRD 6.6), with design 8.2's "predates M7b"
      reason text; every record pair's coupling deltas (8.1: the fifteen
      metrics, each with its direction, never the byReceiver split); the
      per-type block (8.2: pairing by the full identity, added, removed and
      changed entries, the ten metrics' deltas and directions, the kind and
      LCOM4 facts, identity order, the "predates M7b" warning); and the
      `coupling.*` roll-up deltas with 8.3's directions. Records pair by
      key, and through the diff's own `families[]` where the diff matched a
      family under another key (PRD 6.6's matching is M2's rule, not
      M7b's). It runs no tool. --write-expected writes the re-derived
      deltas as JSON.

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
mode, `m7b-notes/m7b-07-checker.md` for the crosscheck mode,
`m7b-notes/m7b-08a-checker.md` for the diff mode) and marked
"Reading" below. The edges mode's inputs are listed at the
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


def read_scan(path):
    """A scan JSON. `report --format json` wraps one in `{scan, snapshot,
    ...}`; that wrapper is refused with a clear message, not read as a scan."""
    scan = read_json(path, "scan JSON")
    if isinstance(scan, dict) and "scan" in scan and "targets" not in scan:
        fail(f"scan JSON {path} is a report JSON (`report --format json`); pass its `scan` member "
             "(for example `jq .scan`)")
    return scan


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

    # A dotted type name's parts: a name in backticks or bare, with the
    # module selector that may lead it.
    NAME = re.compile(rb"(?:`([^`\r\n]+)`|((?:[A-Za-z0-9_$]|[\x80-\xff])+))")
    SPACE = re.compile(rb"(?:\s|//[^\r\n]*)*")
    COMMENT_EDGE = re.compile(rb"/\*|\*/")

    def skip_space(self, index):
        """The first offset from `index` on that is in no space and in no
        comment; block comments nest."""
        while True:
            index = self.SPACE.match(self.body, index).end()
            if self.body[index:index + 2] != b"/*":
                return index
            depth = 0
            for edge in self.COMMENT_EDGE.finditer(self.body, index):
                depth += 1 if edge.group() == b"/*" else -1
                index = edge.end()
                if depth == 0:
                    break
            else:
                return len(self.body)

    def skip_arguments(self, index):
        """The offset after the generic arguments that start at `index`."""
        depth = 0
        while index < len(self.body):
            name = self.NAME.match(self.body, index)
            if name is not None:
                index = self.skip_space(name.end())
                continue
            text = self.body[index:index + 2]
            depth += {b"<": 1, b">": -1}.get(text[:1], 0)
            index = self.skip_space(index + (2 if text == b"->" else 1))
            if depth == 0:
                break
        return index

    def last_name(self, offset, spelling):
        """The last component of the dotted type name at `offset`, without
        its backticks, when the components there join to `spelling`; None
        when they don't (`[Int]`, spelled `Array`)."""
        names, index = [], offset
        while True:
            match = self.NAME.match(self.body, self.skip_space(index))
            if match is None:
                return None
            index = self.skip_space(match.end())
            if self.body[index:index + 2] == b"::":
                index += 2
                continue
            names.append(nfc((match.group(1) or match.group(2)).decode("utf-8", "replace")))
            if ".".join(names) == spelling:
                return names[-1]
            if self.body[index:index + 1] == b"<":
                index = self.skip_arguments(index)
            if self.body[index:index + 1] != b".":
                return None
            index += 1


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
# `conditionalReferences` is store v10's and scan schema 13's (erratum E15).
EDGE_COLUMNS = ["kinds", "targetClass", "weakOrUnowned", "references", "aliasOnly", "file", "line",
                "conditionalReferences"]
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


PATH_PIECE = re.compile(r"`[^`]*`|[^`.]|(\.)", re.DOTALL)


def path_components(path):
    """Erratum E12: a type path's components as written. A dot between
    backticks belongs to the name they escape."""
    components = [""]
    for piece in PATH_PIECE.finditer(path):
        if piece.group(1):
            components.append("")
        else:
            components[-1] += piece.group(0)
    return components


def bare_name(component):
    """Erratum E12: a component without the backticks that escape it."""
    return component[1:-1] if re.fullmatch(r"`[^`]+`", component) else component


def spelled_names(path):
    """A type path's names as written: its components without backticks."""
    return tuple(bare_name(component) for component in path_components(path))


def path_names(path):
    """A type path's names, as a tuple to compare: its components without
    backticks, in NFC, as Swift's String compares them (erratum E14)."""
    return tuple(map(nfc, spelled_names(path)))


def key_tuple(key):
    """A SwiftCodeMetrics TypeKey as a hashable value, its texts in NFC: two
    keys whose texts are canonically equal are one, as they are there."""
    local = key.get("localTo")
    return (nfc(key["module"]), same_text(key["path"]), key.get("file") and nfc(key["file"]),
            None if local is None else same_text((local["module"], local["text"], local.get("file"))))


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
        """Design 3.2's primary order: file in the walk's order (code point
        order on the NFC names, so NFC order), start."""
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
        self.names = tuple(map(nfc, self.key["path"]))  # to compare, as path_names
        self.path = ".".join(self.key["path"])
        self.stored_path = self.path  # spelled by its primary record (erratum E12)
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
        declared = {}                 # record index -> the probe's declaration
        self.scoped_paths = defaultdict(set)  # file -> paths of the types it declares file-scoped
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
                continue
            declared[record.index] = declaration
            if declaration["isLocal"] != record.is_local:
                self.notes.append(f"{record.module}.{record.name} at {record.file}:{line}: isLocal scan "
                                  f"{record.is_local}, probe {declaration['isLocal']}")
            if not record.is_local and self.declared_file_scoped(declaration):
                self.scoped_paths[record.file].add(record.name)
        self.file_scoped = {}
        for record in self.records:
            if record.kind == "extension":
                continue
            scoped = record.index in declared and not record.is_local and self.in_scoped_path(record)
            self.file_scoped[record.index] = scoped
            if scoped:
                self.tallies["type records file-scoped by their own declaration"
                             if self.declared_file_scoped(declared[record.index])
                             else "type records file-scoped by another declaration of their path"] += 1

    @staticmethod
    def declared_file_scoped(declaration):
        """Whether a declaration makes its type file-scoped where it stands:
        it writes `private` or `fileprivate`, or lies directly in a type
        that is file-scoped so, or in an extension that writes one. The
        modifier of a private extension says nothing of the extended type."""
        scoped = False
        for component in declaration["components"]:
            written = component.get("access") in ("private", "fileprivate")
            scoped = written or (scoped and component["kind"] != "extension")
        return scoped

    def in_scoped_path(self, record):
        """PRD 7.5's `typeFile`: whether one of the types on the record's
        path is file-scoped. The path names them, so a type declared in
        `extension Same` is file-scoped when its file declares `Same`, or a
        type `Same` is nested in, so; another file's `Same` doesn't count.
        Paths compare component by component as the records write them:
        backticks count, a dot between them doesn't split (erratum E12), and
        an extension that names its type another way (`Core.Same`, a
        typealias, without its backticks) isn't matched. SwiftCodeMetrics'
        key is read apart from this, and where the two differ
        `make_identities` expects the scan's warning. Paths compare by
        their characters as written, not in NFC: Swift takes two spellings
        of one accented name as two types, and one can be private while the
        other isn't (issue 77)."""
        components = path_components(record.name)
        paths = self.scoped_paths[record.file]
        return any(".".join(components[:count]) in paths for count in range(1, len(components) + 1))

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

    def outermost_extension(self, record):
        """The outermost extension record holding `record`, or None."""
        enclosing = [other for other in self.records_in[record.file]
                     if other.kind == "extension" and other is not record and other.contains(record)]
        return min(enclosing, key=lambda other: (other.start_offset, -other.end_offset)) if enclosing else None

    def expected_path(self, record):
        """Design 3.2's expected SwiftCodeMetrics path of a non-local
        record, as names without backticks (erratum E12), to compare."""
        return tuple(map(nfc, self.expected_spelling(record)))

    def expected_spelling(self, record):
        """`expected_path`, its names spelled as written."""
        outermost = self.outermost_extension(record)
        if outermost is None:
            return spelled_names(record.name)
        fact = self.fact_of.get(outermost.index)
        prefix = outermost.name + "."
        if fact is None or fact.holder is None:
            self.undecided.append(f"type record {record.module}.{record.name} at {record.file}:{record.start[0]}: "
                                  "its extension joins no extension of a SwiftCodeMetrics type, so design 3.2 "
                                  "gives it no expected path (its name is used)")
            return spelled_names(record.name)
        if not record.name.startswith(prefix):
            self.undecided.append(f"type record {record.module}.{record.name}: its name doesn't start with its "
                                  f"extension's rendered name {outermost.name!r} (its name is used)")
            return spelled_names(record.name)
        return tuple(fact.holder.key["path"]) + spelled_names(record.name[len(prefix):])

    def spelled_path(self, entry):
        """Erratum E12: the names of a type and the components its stored
        path has, one for each. A group's are SwiftCodeMetrics' names, in the
        first by code points of the spellings its extensions write. A
        nominal type's names are spelled as its primary record's name
        spells them, going back from the last while the two name the same;
        the rest, when an extension holds the record, as the extended
        type's stored path spells them. SwiftCodeMetrics splits the name of
        another module's type at each dot, one inside backticks too, so a
        group's split names are put together as the extension has them."""
        names, spelled = list(entry.key["path"]), list(entry.key["path"])
        if entry.is_group:
            written = [spelled_names(fact.record.name)[-len(names):] for fact in entry.facts if fact.record is not None]
            written = [list(path) for path in written if tuple(map(nfc, path)) == entry.names]
            names = min(written, default=names)
            return names, list(names)
        if entry.primary is None:
            return names, spelled
        if not entry.primary.is_local:
            extension = self.outermost_extension(entry.primary)
            fact = self.fact_of.get(extension.index) if extension else None
            if fact is not None and fact.holder is not None:
                held = len(fact.holder.names)
                outer_names, outer = self.spelled_path(fact.holder)
                if fact.holder.is_group:
                    given = [bare_name(component) for component in path_components(extension.name)]
                    for start in range(len(given)):
                        whole = given[start:]
                        pieces = [nfc(piece) for name in whole for piece in name.split(".") if piece]
                        if len(whole) < held and pieces == list(fact.holder.names):
                            outer_names, outer = whole, whole
                            break
                names[:held], spelled[:held] = outer_names, outer
        written = path_components(entry.primary.name)
        for back in range(1, min(len(written), len(names)) + 1):
            name = bare_name(written[-back])
            if nfc(name) != nfc(names[-back]):
                break
            spelled[-back] = names[-back] if name == written[-back] else written[-back]
        return names, spelled

    def join_nominals(self):
        nominal = [record for record in self.records if record.kind != "extension"]
        by_expected = defaultdict(list)
        by_local_name = defaultdict(list)
        for record in nominal:
            if record.is_local:
                by_local_name[(record.module, path_names(record.name))].append(record)
            else:
                by_expected[(record.module, self.expected_path(record))].append(record)
        claims = defaultdict(list)
        for entry in self.results:
            if entry.is_group:
                continue
            target = self.target(entry.key["module"])
            if entry.key.get("localTo") is None:
                for record in by_expected[(target, entry.names)]:
                    if entry.key.get("file") is None or record.file == entry.key["file"]:
                        claims[record.index].append(entry)
                continue
            self.resolve_local(entry)
        in_order = self.local_records_in_order(by_local_name)
        for entry in self.results:
            if entry.is_group or entry.key.get("localTo") is None:
                continue
            target = self.target(entry.key["module"])
            if id(entry) in in_order:
                claims[in_order[id(entry)].index].append(entry)
                continue
            if entry.area is None:
                # Reading 18b: no SwiftCodeMetrics record has the localTo key
                # (its `<context>` key of an initial value or attributes) and
                # the order doesn't tell its record, so the type joins the
                # module's local records of its path that lie in no
                # SwiftStats function record.
                for record in by_local_name[(target, entry.names)]:
                    if (entry.key.get("file") is None or record.file == entry.key["file"]) \
                            and self.in_no_function(record):
                        claims[record.index].append(entry)
                continue
            area_file, area_start, area_end = entry.area
            for record in by_local_name[(target, entry.names)]:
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
        for entry in self.results:
            entry.stored_path = ".".join(self.spelled_path(entry)[1])
        joined = {record.index for entry in self.results for record in entry.records}
        for record in nominal:
            if record.index not in joined:
                # Reading 20: <path> is the record's own name.
                self.exact(f"type {record.module}.{record.name} in {record.file} has no SwiftCodeMetrics type")

    def local_records_in_order(self, by_local_name):
        """Reading 18d: the record of each local type whose name (module and
        path) a type with no area has, by id. Both tools list types in source
        order, so when there are as many records of a name as types, the first
        belongs to the first, and so on. The product finds the initial value
        or attributes in the source instead, so this checks it another way.
        A name is left out when the counts differ, or when a record isn't in
        its type's file or area. The counts differ when one initial value
        holds two types of a name, which are one type, and another place
        holds a third: this check then fails, although the scan is right
        (Docs/m7b-results.md, Known limits)."""
        named = defaultdict(list)
        for entry in self.results:
            if not entry.is_group and entry.key.get("localTo") is not None:
                named[(self.target(entry.key["module"]), entry.names)].append(entry)
        found = {}
        for name, entries in named.items():
            records = sorted(by_local_name[name], key=TypeRecord.order)
            if len(records) != len(entries) or all(entry.area is not None for entry in entries):
                continue
            pairs = list(zip(entries, records))
            if all(self.may_hold(entry, record) for entry, record in pairs):
                found.update((id(entry), record) for entry, record in pairs)
        return found

    @staticmethod
    def may_hold(entry, record):
        """Whether `record` is in the file and area of the local type
        `entry`, as far as it has them."""
        if entry.key.get("file") is not None and record.file != entry.key["file"]:
            return False
        if entry.area is None:
            return True
        file, start, end = entry.area
        return record.file == file and start <= record.start_offset and record.end_offset <= end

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
        """Reading 17: one record, several results. A non-local record whose
        name differs from another's in canonical form alone can be claimed
        by both their results, one keyed by file and one not; it goes to
        those spelled as it is, when there are any."""
        if not record.is_local:
            path = self.expected_spelling(record)
            entries = [entry for entry in entries if tuple(entry.key["path"]) == path] or entries
            if len(entries) == 1:
                return entries[0]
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
                identity = (target, entry.stored_path, "", "extensionGroup", "")
            else:
                if entry.primary is None:
                    continue
                scoped = self.file_scoped.get(entry.primary.index, False)
                type_file = entry.primary.file if scoped else ""
                scm_file = entry.key.get("file")
                if (scm_file is not None) != scoped or (scoped and scm_file != entry.primary.file):
                    self.exact(f"SwiftCodeMetrics and SwiftStats disagree on whether {entry.path} is file-scoped")
                identity = (target, entry.stored_path, type_file, "nominal", entry.local_to)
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
                    "conditionalReferences": 0,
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
        credited = defaultdict(list)  # edge -> [(alias, position or None, in an #if)]

        # Erratum E15: inside an `#if` block of the probe's, whichever clause, in
        # each file that may hold the reference and has its name at its offset;
        # in each that may hold it, when none has.
        blocks = {file["path"]: file["ifConfigBlocks"] for module in probe["modules"] for file in module["files"]}

        def is_conditional(files, offset, spelling):
            named = [file for file in files if self.sources.text(file).last_name(offset, spelling) is not None]
            return bool(files) and all(any(low <= offset < high for low, high in blocks[file])
                                       for file in (named or files))

        def credit(target, source, reference, files, how):
            destination = self.identity_of_key.get((target, key_tuple(reference["target"])))
            if destination is None:
                self.tallies[f"{how} references: target joins no stored type"] += 1
                return
            if (source, destination) not in self.edges:
                self.tallies[f"{how} references: no stored edge for the pair"] += 1
                return
            position = (files[0], reference["utf8Offset"]) if len(files) == 1 else None
            # Both are SwiftCodeMetrics' names without backticks, so a raw
            # identifier's may hold dots (erratum E12). The source tells a
            # dot in a name from one between two (issue 70).
            spelling, last = nfc(reference["spelling"]), nfc(reference["target"]["path"][-1])
            written = {name for name in (self.sources.text(file).last_name(reference["utf8Offset"], spelling)
                                         for file in files) if name is not None}
            if len(written) == 1:
                spelling = written.pop()
                alias = spelling not in (last, "Self")
            else:
                alias = not any(("." + spelling).endswith("." + name) for name in (last, "Self"))
            conditional = is_conditional(files, reference["utf8Offset"], nfc(reference["spelling"]))
            credited[(source, destination)].append((alias, position, conditional))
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
                    credit(module["target"], source, reference, [path], "function")
        for entry in self.stored:
            candidates = [(record.file, record.start_offset, record.end_offset) for record in entry.records]
            candidates += [(fact.file, fact.start, fact.end) for fact in entry.facts]
            for reference in entry.result["declarationTypeReferences"]:
                if reference.get("bucket") != "module" or reference.get("target") is None:
                    continue
                offset = reference["utf8Offset"]
                holding = [candidate for candidate in candidates if candidate[1] <= offset < candidate[2]]
                credit(entry.module["target"], entry.identity, reference,
                       [candidate[0] for candidate in holding], "declaration")
        for edge, references in credited.items():
            values = self.edges[edge]
            values["conditionalReferences"] = sum(conditional for _, _, conditional in references)
            values["references"] = len(references)
            values["aliasOnly"] = all(alias for alias, _, _ in references)
            positioned = sorted(position for _, position, _ in references if position is not None)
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
        "nullable": {"file", "line", "conditionalReferences"},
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
# The columns a migration after v7 adds, and the user_version they come with.
ADDED_COLUMNS = {("syntaxTypeEdge", "conditionalReferences"): 10}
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
             (12, "siteExtensionHead"), (13, "sitePlain"), (14, "memberCase"), (15, "member"),
             (16, "siteAttributeName"), (17, "siteForeignPlain")]
NAMED_MASK = sum(1 << bit for bit, _ in MASK_BITS)
SITE_BITS = (1 << 10) | (1 << 11) | (1 << 12) | (1 << 13) | (1 << 16) | (1 << 17)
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
    """Design 7.1 and 7.3's shape: user_version 7 or later, migration v7, the six
    tables with their columns, NULLs, keys, indexes and cascade, and the 25
    function columns. Returns the tables that exist."""
    verdict.section("the v7 schema (design 7.1, 5.4)")
    version = database.execute("PRAGMA user_version").fetchone()[0]
    verdict.result("PRAGMA user_version is 7 or later", version >= 7, str(version))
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
        # An older store has no column a later migration adds.
        expected = [name for name in shape["columns"] if version >= ADDED_COLUMNS.get((table, name), 7)]
        problems = [f"no column {name}" for name in expected if name not in columns]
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
    outside = []
    json_differences(without_coupling_parts(report), without_coupling_parts(scan), "report", outside)
    verdict.info("the whole stored report equals the scan JSON" if not whole else
                 "outside M7b's parts the stored report equals the scan JSON" if not outside else
                 f"note: the whole stored report differs from the scan JSON in {len(outside)} places outside "
                 "M7b's parts (information; M7b doesn't own them)")


def without_coupling_parts(report):
    """`report` less the parts `coupling_parts` compares, as shallow copies,
    so the rest can be compared on its own."""
    if not isinstance(report, dict):
        return report
    rest = {key: value for key, value in report.items() if key not in ("schemaVersion", "syntaxCoupling")}
    if isinstance(rest.get("metrics"), dict):
        rest["metrics"] = {key: value for key, value in rest["metrics"].items()
                           if key not in ("couplingDefinition", "platformTable", "swiftSyntax")}
    for name in ("records", "rollups"):
        if isinstance(rest.get(name), list):
            rest[name] = [{key: value for key, value in entry.items() if key != "coupling"}
                          if isinstance(entry, dict) else entry for entry in rest[name]]
    if isinstance(rest.get("index"), dict):
        rest["index"] = {key: value for key, value in rest["index"].items()
                         if key not in ("typeEdges", "systemModules")}
    return rest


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
        conditional = row.get("conditionalReferences")
        if conditional is not None and not 0 <= conditional <= row["references"]:
            problems.append(f"{name}: {conditional!r} of {row['references']!r} references in an #if (erratum E15)")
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
        differences += [f"{name}: {column} stored {stored[pair].get(column)!r}, scan JSON "
                        f"{by_pair[pair].get(column)!r}" for column in EDGE_COLUMNS
                        if stored[pair].get(column) != normalized(column, by_pair[pair].get(column))]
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
        if mask & (1 << 13) and mask & ((1 << 3) | (1 << 4)) == 1 << 4:
            problems.append(f"{name}: a plain site at home in a row with foreign references alone (erratum E17)")
        if mask & (1 << 17) and not mask & (1 << 4):
            problems.append(f"{name}: a foreign plain site without a foreign reference (erratum E17)")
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
    scan = read_scan(args.scan)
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
# Step 6b: the edges mode (design 5.1-5.5 with errata E6, E7 and E10, 10.2-10.3)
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

# Design 5.5: the `edges:` option's text, verbatim (reading 54), as erratum
# E10 amends it, the attribute name among the sites, the importing files
# since token v4 (2026-12-26), and the foreign plain site since v5 (erratum
# E17, issue 174). Token v6 (2026-12-29) has v5's words: an enum case
# pattern's base is no qualifier (erratum E7), nor an explicit init's, a
# pattern's base is found whatever it spells, also before a module selector,
# and a typealias's base is a qualifier (erratum E18).
EDGES_RULE = ("v6: every non-test referrer of a production type by USR, with the OR of: edge, same or other "
              "target, owner or foreign target, nested, implicit, type mention (qualifier, signature, attribute "
              "name, extension head, plain site, foreign plain site, from SwiftStats' parse), enum case member, "
              "other member; and each target's system-module dependencies and its module edges' importing files, "
              "among the scanned files")
MASK_BIT = {name: 1 << bit for bit, name in MASK_BITS}
# Design 5.3's site classes as the probe's `sites` mode spells them, in the
# order its steps are tried (attributeName's between 3 and 4, erratum E10).
SITE_MASK = {"qualifier": MASK_BIT["siteQualifier"], "signature": MASK_BIT["siteSignature"],
             "attributeName": MASK_BIT["siteAttributeName"], "extensionHead": MASK_BIT["siteExtensionHead"],
             "plain": MASK_BIT["sitePlain"]}
# libIndexStore numbers (indexstore_functions.h): the implicit role, and the
# typealias, enum constant and constructor symbol kinds (design 5.2 bit 8 and
# 14; 5.3).
INDEX_ROLE_IMPLICIT = 1 << 8
INDEX_KIND_TYPEALIAS = 11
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
    """What tells one row from another: the USRs, by scalars, a symbol
    container's included, and any other container's description in NFC, so
    two canonically equal ones name one row, as they do in M7."""
    origin = item.get("from")
    container = item.get("fromContainer")
    if isinstance(container, str) and not container.startswith("symbol:"):
        container = nfc(container)
    return (item["to"]["usr"], origin["usr"] if origin else None, container)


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
        self.pairs = {}                    # (referrer in NFC, usr) -> evidence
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
        the referrer is the owner type, else the container. Readings 56-58.

        M7 tells containers apart by Swift's String, which takes canonically
        equal texts as one, so two containers spelled in two such ways are one
        referrer of a type: one row, with both masks and the earlier place
        (Docs/m7b-decisions.md, 2026-12-18), spelled as the first of them by
        code points, whichever file is read first (erratum E14's rule, for
        this row since 2026-12-24). A symbol container is its USR, told apart
        by scalars (2026-12-22)."""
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
            # An owner or a symbol is its USR, told apart by scalars; any
            # other container in NFC.
            by_usr = owner is not None or referrer[0] == "symbol"
            told_by = referrer if by_usr else tuple(nfc(part) for part in referrer)
            evidence = self.pairs.get((told_by, referenced))
            if evidence is None:
                evidence = {"mask": 0, "first": None, "mentions": set(), "foreign": set(), "referrer": referrer,
                            "spellings": set()}
                self.pairs[(told_by, referenced)] = evidence
            evidence["spellings"].add(referrer)
            if owner is None:
                evidence["referrer"] = min(evidence["spellings"], key=container_description)
            evidence["mask"] |= mask
            position = (path, occurrence["line"], occurrence["column"])
            if evidence["first"] is None or position < evidence["first"]:
                evidence["first"] = position
            if mention is not None:
                evidence["mentions"].add(mention)
                if mask & MASK_BIT["foreignTarget"]:
                    evidence["foreign"].add(mention)
                self.mentions[path].add(mention[1:])
                self.mention_usrs[mention].add(usr)
            self.notes["counted references"] += 1

    def derive_system_modules(self):
        """Design 5.4: per target, the distinct module of every unit
        dependency with isSystem, over the units M7's module edges read
        (u7's `edges`: read units whose module is a package target and whose
        main file is a scanned one). Reading 59."""
        coupling = self.coupling
        found = set()
        for unit in coupling.join.read_units:
            target = coupling.described.by_module.get(unit["module"])
            relative = coupling.package.relative(unit["mainFile"], target and target["name"])
            if target is None or relative not in coupling.package.files:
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
        (reading 60), or that is a typealias's (erratum E18). Not where an
        enum case stands too: the index files a pattern's written type again
        at the case name (erratum E7). After a module selector the two stand
        apart, the type at the module, and the probe tells (erratum E18)."""
        coupling = self.coupling
        found = set()
        cases = self.case_positions(path)
        for occurrence in coupling.join.occurrences_by_file.get(path, []):
            usr = occurrence["usr"]
            if (usr in coupling.types or occurrence["kind"] == INDEX_KIND_TYPEALIAS
                    or (occurrence["kind"] == INDEX_KIND_CONSTRUCTOR and coupling.owner(usr) in coupling.types)):
                found.add((occurrence["line"], occurrence["column"]))
        return found - cases

    def case_positions(self, path):
        """Where the file holds an occurrence (any role) of an enum case."""
        return {(occurrence["line"], occurrence["column"])
                for occurrence in self.coupling.join.occurrences_by_file.get(path, [])
                if occurrence["kind"] == INDEX_KIND_ENUM_CONSTANT}

    def sites_request(self):
        return {
            "root": self.coupling.package.root,
            "files": [{"path": path,
                       "mentions": [{"line": line, "column": column, "name": name}
                                    for line, column, name in sorted(self.mentions[path])],
                       "qualifiers": [{"line": line, "column": column}
                                      for line, column in sorted(self.qualifying_positions(path))],
                       "cases": [{"line": line, "column": column}
                                 for line, column in sorted(self.case_positions(path))]}
                      for path in sorted(self.mentions)],
        }

    def apply_sites(self, answers):
        """Each mention's site bit from the probe; a mention with no token
        is plain and counted (design 5.1, 5.3 step 1; reading 66), and a
        plain one abroad has a bit of its own (erratum E17). Returns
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
                bit = SITE_MASK.get(site, SITE_MASK["plain"])
                if bit == SITE_MASK["plain"] and mention in evidence["foreign"]:
                    bit = MASK_BIT["siteForeignPlain"]  # Erratum E17: an extension of the owner in another target
                evidence["mask"] |= bit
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
        for (_, usr), evidence in self.pairs.items():
            referrer = evidence["referrer"]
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
    (toUsr, fromUsr, fromContainer), the container in NFC, then their
    orders. A container's spelling is compared by its scalars, as a field."""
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
                # Escaped: two spellings of one container print alike.
                show = ascii if name == "fromContainer" else repr
                differences.append(f"{what}: {describe_edge(item)}: {name} mine {show(item.get(name))}, "
                                   f"theirs {show(other.get(name))}")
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
    merged = sum(1 for evidence in model.pairs.values() if len(evidence["spellings"]) > 1)
    if merged:
        verdict.info(f"{merged:>7}  container rows that merge canonically equal descriptions, spelled as the first "
                     "by code points")
    for _, name in MASK_BITS:
        verdict.info(f"{sum(1 for item in items if name in item['mask']):>7}  rows with {name}")
    verdict.info(f"{model.notes['counted references']:>7}  counted references")
    for site, count in sorted(model.site_counts().items()):
        verdict.info(f"{count:>7}  type mentions classed {site}")
    verdict.info(f"{len(model.system_modules):>7}  system-module pairs")
    verdict.info(f"{cycles:>7}  cycles over the edge rows")


def mode_edges(args):
    scan = read_scan(args.scan)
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
    # A type inside a macro's closure has no type record, which the scan warns of.
    stated = index_check.stated_unplaced_types(scan)
    verdict.result("every type is placed on a type record (u7's placement), but those the scan's warning counts",
                   stated == ([len(coupling.unplaced_types)] if coupling.unplaced_types else []),
                   f"{len(coupling.unplaced_types)} unplaced; the scan's warnings {stated or 'none'}")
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
# Step 7: the crosscheck mode (design 6.1-6.8, 9.1's errata, 10.3)
#
# Inputs it trusts (design 6.1, 6.8), from the store when --store is given
# (else from the scan JSON, said in the output):
# - syntax: `syntaxType` (identity, isTest, file, line, cycle),
#   `syntaxTypeEdge` (endpoints, kinds, targetClass, aliasOnly, references,
#   those in an `#if`, first position), `syntaxModuleEdge`, and the module-scope
#   `coupling.module.*` roll-up metrics;
# - index: the `index` collector's state, reason and options, `typeIndex`,
#   `typeEdge`, `indexSystemModule`, `moduleEdge`, and `function.usrReason`
#   (tallied only: reading 76);
# - the scan's own facts: the type records (module, name, kind, file,
#   range, ifConfig) and targets (name, type, isTest) from the stored
#   report blob, the function records' key, module, typePath, typeFile and
#   parentKey (to find a local type's `localTo` record and its owner, rules
#   12 and 13), and the report's schema version.
# Nothing of SwiftStats' cross-check is read: every item, kind, count and
# order below is written from design 6.2-6.7's words. Readings are marked
# "Reading" and listed in m7b-notes/m7b-07-checker.md (71 onwards); 89,
# 90 and 103 (rule 13) are in m7b-notes/m7b-11-checker.md. 91-102 are the
# diff mode's (m7b-notes/m7b-08a-checker.md).

# Design 6.3: the fixed kind list (raw value, group) in list order, with
# `unclassified` last; rows marked "fan-out only" are never produced. A
# kind's row number is its place in this list, and the rules below name
# kinds, never row numbers, so the list can grow without renumbering them.
# Step 11 (Docs/m7b-decisions.md, 2026-12-10; design 9.1 erratum E5) adds
# the 27th listed kind, `localTypePlacement`, as row 13 of group C, after
# `nestingFamily` (reading 89): "a local type's stored properties:
# SwiftCodeMetrics credits the local type, M7 its enclosing type".
# Issue 40 (Docs/m7b-decisions.md, 2026-12-16; design 6.3 erratum E10) adds
# the 28th, `attributeName`, as row 16 of group C, after
# `signatureExpression`: a type named as an attribute, for which
# SwiftCodeMetrics makes no type edge.
# Design 6.2's erratum E14 (Docs/m7b-decisions.md, 2026-12-18): two texts that
# are canonically equal name one type, as Swift's String compares them, so this
# mode compares every text of a type in NFC, and it writes a key its facts hold
# in several spellings in the one that comes first by code points. A container's
# description follows the same rule among the rows of its one referrer. Module
# pairs compare as they are.
# Design 6.3's erratum E17 (issue 174) tells a plain mention in an extension
# abroad from one at home (rule 11), follows a local type's family through the
# types around it (rule 12) and, where the index has the local type's own edge
# too, wants a mention that can be its in the owner's edge (rule 13).
# Design 6.3's erratum E15 (issue 147): a syntax-only edge no rule explains is
# `buildConfiguration` when every reference behind it is in an `#if`.
CROSS_KINDS = [(number, name, group) for number, (name, group) in enumerate([
    ("buildConfiguration", "A"), ("pluginTarget", "A"), ("noIndexValue", "A"), ("noSyntaxValue", "A"),
    ("identityShared", "A"), ("crossModuleCycle", "B"), ("crossModule", "B"), ("systemModule", "B"),
    ("reexport", "B"), ("testScope", "B"), ("extensionPlacement", "C"), ("nestingFamily", "C"),
    ("localTypePlacement", "C"), ("qualifierReference", "C"), ("signatureExpression", "C"),
    ("attributeName", "C"), ("ownerlessReferrer", "C"), ("nestedFunctionCall", "C"),
    ("localTypeConstructor", "C"), ("labels", "C"),
    ("inferredReceiver", "D"), ("implicitMemberCase", "D"), ("overloadMerge", "D"), ("receiverSplit", "D"),
    ("typealiasExpansion", "D"), ("callableValue", "D"), ("implicitOnly", "D"), ("unindexedSymbol", "D"),
    ("unclassified", "-"),
], start=1)]
KIND_NAME = {number: name for number, name, _ in CROSS_KINDS}
KIND_NUMBER = {name: number for number, name, _ in CROSS_KINDS}
KIND_GROUP = {name: group for _, name, group in CROSS_KINDS}
UNCLASSIFIED = KIND_NUMBER["unclassified"]
# Design 6.6: the kinds no M7b rule produces, in list order.
NOT_PRODUCED = ["nestedFunctionCall", "localTypeConstructor", "labels", "overloadMerge", "receiverSplit",
                "callableValue", "unindexedSymbol"]
PRODUCED_KINDS = [name for _, name, _ in CROSS_KINDS if name not in NOT_PRODUCED]
# Design 6.6: one family spelling and order; sides in item order.
FAMILIES = ["modulePairs", "moduleValues", "edges", "referrers", "cycles", "testModules"]
AGREEMENT_FAMILIES = FAMILIES[:5]  # Reading 74
SIDES = ["index", "syntax", None]
# Design 6.2.2: the module values compared, in their order.
CROSS_VALUES = ["ceAll", "cePackage", "caDirect", "caTests", "instability"]
# Design 6.2.1: the modules SwiftCodeMetrics' `ceAll` leaves out.
IMPLICIT_MODULES = {"Swift", "_Concurrency", "_StringProcessing"}
# Rule 8 (design 6.3, as amended by errata E8 and E9): modules
# the toolchain implies, whose imports the index never records, active or not.
TOOLCHAIN_MODULES = {"SwiftShims", "Builtin"}
# Design 6.5: the "not compared" texts (reading 72 for the backticks).
NOT_COMPARED_TEXTS = {
    "predatesM7": "the scan predates M7's index results",
    "noIndexRows": "the index holds no production type and no module edge",
    "indexPredatesM7b": "the index results predate M7b (no `edges:` rule)",
}
FIRST_M7_SCHEMA = 9
# Design 6.6: the item fields per (family, side), besides family, kind, side.
ITEM_FIELDS = {
    ("modulePairs", "index"): {"fromModule", "toModule", "edgeKind", "references", "files"},
    ("modulePairs", "syntax"): {"fromModule", "toModule", "facts", "conditionalFacts", "exportedFacts", "conditions",
                                "files"},
    ("moduleValues", None): {"module", "value", "syntax", "index", "explainedBy"},
    ("edges", "index"): {"from", "to", "rows", "mask", "file", "line", "column"},
    ("edges", "syntax"): {"from", "to", "kinds", "targetClass", "aliasOnly", "references", "file", "line"},
    ("referrers", "index"): {"to", "from", "fromContainer", "mask", "file", "line", "column"},
    ("referrers", "syntax"): {"to", "from"},
    ("cycles", "index"): {"members", "overlapping"},
    ("cycles", "syntax"): {"members", "overlapping"},
    ("testModules", "syntax"): {"module", "syntaxEdges"},
}
ENDPOINT_FIELDS = {"module", "typePath", "typeFile", "kindClass", "localTo", "sharedBy"}
QUALIFIER, SIGNATURE, EXTENSION_HEAD = (1 << 10), (1 << 11), (1 << 12)
REFERENCE_CLASSES = (1 << 8) | (1 << 9) | (1 << 14) | (1 << 15)
# Erratum E17: the mentions a local type's stored property, case or clause can
# be, so what rule 13 looks for in its owner's edge when M7 has the local
# type's own.
DECLARATION_SITES = MASK_BIT["sitePlain"] | MASK_BIT["siteAttributeName"]


def mask_value(names, problems, where):
    value = 0
    for name in names or []:
        if name not in MASK_BIT:
            problems.append(f"{where}: unknown mask bit {name!r}")
            continue
        value |= MASK_BIT[name]
    return value


def same_text(parts):
    """`parts` in NFC: equal exactly when Swift's String takes every part of
    the two as equal (design 6.2's erratum E14); a part that is None stays."""
    return tuple(part and nfc(part) for part in parts)


def first_position(positions):
    """Design 5.1's "first": (file in code point order, line, column),
    among those with a file; None when none has one."""
    known = [position for position in positions if position[0] is not None]
    return min(known) if known else None


class CrossFacts:
    """Design 6.1's inputs, read from the store (design 6.8) or the scan JSON."""

    def __init__(self):
        self.source = ""
        self.schema = None
        self.index_run = None
        self.targets = {}
        self.syntax_types = []
        self.syntax_edges = []
        self.syntax_cycles = []
        self.syntax_pairs = []
        self.syntax_values = {}
        self.index_types = []
        self.type_edges = []
        self.system_modules = set()
        self.module_edges = []
        self.type_records = []
        self.function_records = {}
        self.function_usrs = defaultdict(set)
        self.usr_reasons = Counter()
        self.problems = []

    def read_targets(self, report):
        for target in report.get("targets", []):
            self.targets[target["name"]] = {"type": target.get("type"), "isTest": bool(target.get("isTest"))}
        self.type_records = report.get("types", [])

    @staticmethod
    def identity(item):
        return (item["module"], item["typePath"], item.get("typeFile") or "", item["kindClass"], item.get("localTo") or "")


def facts_from_scan(scan):
    facts = CrossFacts()
    facts.source = "the scan JSON"
    facts.schema = scan.get("schemaVersion")
    run = next((c for c in scan.get("collectors", []) if c.get("name") == "index"), None)
    if run is not None:
        facts.index_run = {"state": run.get("state"), "reason": run.get("reason"), "options": run.get("options", [])}
    facts.read_targets(scan)
    for record in scan.get("records", []):
        facts.function_records[record["key"]] = (record.get("module"), record.get("typePath"), record.get("typeFile"),
                                                 record.get("parentKey"))
    block = scan.get("syntaxCoupling") or {}
    for item in block.get("types", []):
        facts.syntax_types.append({"identity": CrossFacts.identity(item), "isTest": bool(item.get("isTest")),
                                   "file": item.get("file"), "line": item.get("line")})
    for item in block.get("typeEdges", []):
        facts.syntax_edges.append({
            "from": CrossFacts.identity(item["from"]), "to": CrossFacts.identity(item["to"]),
            "kinds": list(item.get("kinds", [])), "targetClass": item.get("targetClass"),
            "aliasOnly": bool(item.get("aliasOnly")), "references": item.get("references", 0),
            "conditionalReferences": item.get("conditionalReferences"),
            "file": item.get("file"), "line": item.get("line")})
    for cycle in block.get("typeCycles", []):
        facts.syntax_cycles.append([CrossFacts.identity(member) for member in cycle.get("members", [])])
    for item in block.get("moduleEdges", []):
        facts.syntax_pairs.append(dict(item))
    for rollup in scan.get("rollups", []):
        if rollup.get("scope") == "module":
            facts.syntax_values[rollup.get("name")] = ((rollup.get("coupling") or {}).get("module") or {})
    index = scan.get("index") or {}
    for item in index.get("types", []):
        facts.index_types.append({"key": (item["module"], item["typePath"], item.get("typeFile") or "", "nominal"),
                                  "usr": item["usr"], "cycle": item.get("cycle")})
    for number, item in enumerate(index.get("typeEdges") or []):
        source = item.get("from")
        facts.type_edges.append({
            "toUsr": item["to"]["usr"],
            "to": (item["to"]["module"], item["to"]["typePath"], item["to"].get("typeFile") or "", "nominal"),
            "fromUsr": source["usr"] if source else None,
            "from": (source["module"], source["typePath"], source.get("typeFile") or "", "nominal") if source else None,
            "fromContainer": item.get("fromContainer"),
            "mask": mask_value(item.get("mask"), facts.problems, f"index.typeEdges[{number}]"),
            "position": (item.get("file"), item.get("line"), item.get("column"))})
    for item in index.get("systemModules") or []:
        facts.system_modules.add((item["module"], item["systemModule"]))
    for item in index.get("moduleEdges", []):
        facts.module_edges.append({"fromModule": item["fromModule"], "toModule": item["toModule"],
                                   "kind": item.get("kind"), "references": item.get("references"),
                                   "files": item.get("files")})
    for item in index.get("records", []):
        if item.get("reason"):
            facts.usr_reasons[item["reason"]] += 1
        facts.function_usrs[item["key"]].update(filter(None, (item.get("usr"), item.get("usrAccessor"))))
    return facts


def facts_from_store(database, snapshot):
    """The inputs from the snapshot's rows and its report blob (design 6.8)."""
    facts = CrossFacts()
    facts.source = f"the store's snapshot {snapshot}"
    report, detail = stored_report(database, snapshot)
    if report is None:
        facts.problems.append(f"the stored report doesn't read: {detail}")
        report = {}
    facts.schema = report.get("schemaVersion")
    facts.read_targets(report)
    row = database.execute("SELECT state, reason, options FROM collectorRun WHERE snapshotId = ? AND name = 'index'",
                           (snapshot,)).fetchone()
    if row is not None:
        try:
            options = json.loads(row[2] or "[]")
        except ValueError:
            options = []
            facts.problems.append("collectorRun.options of index isn't JSON")
        facts.index_run = {"state": row[0], "reason": row[1], "options": options}
    for key, module, type_path, type_file, reason, parent, usr, accessor in database.execute(
            "SELECT key, module, typePath, typeFile, usrReason, parentKey, usr, usrAccessor FROM function "
            "WHERE snapshotId = ?", (snapshot,)):
        facts.function_records[key] = (module, type_path, type_file, parent)
        facts.function_usrs[key].update(filter(None, (usr, accessor)))
        if reason:
            facts.usr_reasons[reason] += 1
    by_ordinal = {}
    cycles = defaultdict(list)
    for row in store_rows(database, "syntaxType", snapshot):
        identity = (row["module"], row["typePath"], row["typeFile"], row["kindClass"], row["localTo"])
        by_ordinal[row["ordinal"]] = identity
        facts.syntax_types.append({"identity": identity, "isTest": bool(row["isTest"]), "file": row["file"],
                                   "line": row["line"]})
        if row["cycle"] is not None:
            cycles[row["cycle"]].append(identity)
    facts.syntax_cycles = [sorted(cycles[number]) for number in sorted(cycles)]
    for row in store_rows(database, "syntaxTypeEdge", snapshot):
        kinds = row["kinds"]
        if not isinstance(kinds, list):
            kinds = []
            facts.problems.append(f"syntaxTypeEdge {row['fromOrdinal']} -> {row['toOrdinal']}: kinds isn't JSON")
        if row["fromOrdinal"] not in by_ordinal or row["toOrdinal"] not in by_ordinal:
            facts.problems.append(f"syntaxTypeEdge {row['fromOrdinal']} -> {row['toOrdinal']} names no syntaxType")
            continue
        facts.syntax_edges.append({
            "from": by_ordinal[row["fromOrdinal"]], "to": by_ordinal[row["toOrdinal"]], "kinds": kinds,
            "targetClass": row["targetClass"], "aliasOnly": bool(row["aliasOnly"]), "references": row["references"],
            "conditionalReferences": row.get("conditionalReferences"), "file": row["file"], "line": row["line"]})
    for row in store_rows(database, "syntaxModuleEdge", snapshot):
        item = dict(row)
        item.pop("snapshotId", None)
        if not isinstance(item["conditions"], list):
            facts.problems.append(f"syntaxModuleEdge {item['fromModule']} -> {item['toModule']}: conditions isn't JSON")
            item["conditions"] = []
        facts.syntax_pairs.append(item)
    prefix = "coupling.module."
    for name, metric, value in database.execute(
            "SELECT name, metric, value FROM rollupMetric WHERE snapshotId = ? AND scope = 'module' AND metric LIKE ?",
            (snapshot, prefix + "%")):
        field = metric[len(prefix):]
        facts.syntax_values.setdefault(name, {})[field] = value if field == "instability" else int(value)
    for target in facts.targets:
        facts.syntax_values.setdefault(target, {})
    for row in store_rows(database, "typeIndex", snapshot):
        facts.index_types.append({"key": (row["module"], row["typePath"], row["typeFile"], "nominal"),
                                  "usr": row["usr"], "cycle": row["cycle"]})
    for row in store_rows(database, "typeEdge", snapshot):
        owner = row["fromUsr"] is not None
        facts.type_edges.append({
            "toUsr": row["toUsr"], "to": (row["toModule"], row["toTypePath"], row["toTypeFile"], "nominal"),
            "fromUsr": row["fromUsr"],
            "from": (row["fromModule"], row["fromTypePath"], row["fromTypeFile"], "nominal") if owner else None,
            "fromContainer": row["fromContainer"], "mask": row["mask"],
            "position": (row["file"], row["line"], row["column"])})
    for row in store_rows(database, "indexSystemModule", snapshot):
        facts.system_modules.add((row["module"], row["systemModule"]))
    for row in store_rows(database, "moduleEdge", snapshot):
        facts.module_edges.append({"fromModule": row["fromModule"], "toModule": row["toModule"], "kind": row["kind"],
                                   "references": row["references"], "files": row["files"]})
    return facts


def strongly_connected(nodes, edges):
    """The components of size 2 or more of the graph (Tarjan, iterative)."""
    successors = defaultdict(list)
    for source, target in edges:
        successors[source].append(target)
    index, low, on_stack, stack, components = {}, {}, set(), [], []
    counter = 0
    for root in sorted(nodes):
        if root in index:
            continue
        work = [(root, 0)]
        while work:
            node, position = work.pop()
            if position == 0:
                index[node] = low[node] = counter
                counter += 1
                stack.append(node)
                on_stack.add(node)
            following = sorted(successors[node])
            if position < len(following):
                work.append((node, position + 1))
                target = following[position]
                if target not in nodes:
                    continue
                if target not in index:
                    work.append((target, 0))
                elif target in on_stack:
                    low[node] = min(low[node], index[target])
                continue
            if low[node] == index[node]:
                component = set()
                while True:
                    member = stack.pop()
                    on_stack.discard(member)
                    component.add(member)
                    if member == node:
                        break
                if len(component) > 1:
                    components.append(frozenset(component))
            if work:
                parent = work[-1][0]
                low[parent] = min(low[parent], low[node])
    return set(components)


class CrossModel:
    """Design 6.2-6.7, re-derived from CrossFacts."""

    def __init__(self, facts):
        self.facts = facts
        self.problems = list(facts.problems)
        self.not_compared = self.reason()
        self.items = []
        self.agreements = Counter()
        self.excluded = None
        self.edge_items = {}
        if self.not_compared is None:
            self.prepare()
            self.module_pairs()
            self.module_values()
            self.type_edges()
            self.referrers()
            self.cycles()
            self.test_modules()
            self.items.sort(key=self.item_order)

    # -- design 6.5

    def reason(self):
        facts = self.facts
        if facts.schema is None or facts.schema < FIRST_M7_SCHEMA:
            return {"reason": "predatesM7", "text": NOT_COMPARED_TEXTS["predatesM7"]}
        run = facts.index_run
        if run is None:
            self.problems.append("the index collector has no run (state unknown)")
            return {"reason": "needsIndex", "text": "needs index: absent"}
        if run["state"] != "ran":
            text = f"needs index: {run['state']}" + (f", {run['reason']}" if run.get("reason") else "")
            return {"reason": "needsIndex", "text": text}
        if not facts.index_types and not facts.module_edges:
            return {"reason": "noIndexRows", "text": NOT_COMPARED_TEXTS["noIndexRows"]}
        if not any(option.startswith("edges:") for option in run["options"]):
            return {"reason": "indexPredatesM7b", "text": NOT_COMPARED_TEXTS["indexPredatesM7b"]}
        return None

    # -- keys, endpoints and the member rules 1-5

    def prepare(self):
        """The lookups, over copies of the facts with every text that is only
        compared in NFC (erratum E14). What an item shows keeps its spelling:
        a holder's identity as stored is `spelled`."""
        facts = self.facts
        self.targets = {nfc(name): target for name, target in facts.targets.items()}
        self.named_locals = self.locals_by_function()
        self.functions_named = set(self.named_locals.values())
        self.spellings = self.first_spellings()
        self.syntax_types = [
            {"identity": same_text(entry["identity"]), "key": self.key_of(entry["identity"]),
             "localTo": nfc(entry["identity"][4]), "spelled": entry["identity"], "isTest": entry["isTest"],
             "file": entry["file"] and nfc(entry["file"]), "line": entry["line"]}
            for entry in facts.syntax_types]
        self.syntax_holders = defaultdict(list)
        self.type_of = {}
        for syntax_type in self.syntax_types:
            self.syntax_holders[syntax_type["key"]].append(syntax_type)
            self.type_of[syntax_type["identity"]] = syntax_type
        self.index_rows = [dict(row, key=self.index_key(row["key"], row["usr"])) for row in facts.index_types]
        self.index_holders = defaultdict(set)
        for row in self.index_rows:
            self.index_holders[row["key"]].add(row["usr"])
        self.edge_rows = [dict(row, to=self.index_key(row["to"], row["toUsr"]),
                               **{"from": row["from"] and self.index_key(row["from"], row["fromUsr"])})
                          for row in facts.type_edges]
        self.type_records = [dict(record, module=nfc(record["module"]), name=nfc(record["name"]),
                                  file=nfc(record["file"])) for record in facts.type_records]
        self.function_records = {nfc(key): tuple(part and nfc(part) for part in record)
                                 for key, record in facts.function_records.items()}
        self.records_at = defaultdict(list)
        self.records_in = defaultdict(list)
        for record in self.type_records:
            self.records_at[(record["module"], record["file"], record["range"]["start"]["line"])].append(record)
            self.records_in[record["file"]].append(record)
        self.if_config_cache = {}

    def first_spellings(self):
        """Erratum E14: each key in NFC, with the spelling it is written in,
        the first by code points (target, type path, file) of every fact that
        names a type by it, on either side: the syntax types, the ends of the
        syntax edges, the members of the syntax cycles, the typeIndex rows and
        the ends of the typeEdge rows."""
        facts = self.facts
        held = [entry["identity"] for entry in facts.syntax_types]
        held += [edge[end] for edge in facts.syntax_edges for end in ("from", "to")]
        held += [member for members in facts.syntax_cycles for member in members]
        named = {(self.key_of(identity), identity[:4]) for identity in held}
        named |= {(self.index_key(row["key"], row["usr"]), row["key"]) for row in facts.index_types}
        named |= {(self.index_key(row[end], row[end + "Usr"]), row[end])
                  for row in facts.type_edges for end in ("from", "to") if row[end] is not None}
        first = {}
        for key, spelled in named:
            first[key] = min(first.get(key, spelled), spelled)
        return first

    def is_test(self, module):
        return self.targets.get(nfc(module), {}).get("isTest", False)

    def is_plugin(self, module):
        return self.targets.get(nfc(module), {}).get("type") == "plugin"

    def locals_by_function(self):
        """Design 3.5, since 2026-12-27: the local types whose function both
        sides name, as (three-part key and kind class, function) by USR. Read
        from the functions: the compiler builds a local type's USR on its
        function's, so those of `f` are the ones that begin with a USR of `f`
        and with no longer USR of another function (one nested in `f`). Where
        a function has two of one key, they aren't told apart."""
        facts = self.facts
        wanted = {same_text(entry["identity"]) for entry in facts.syntax_types if entry["identity"][4]}
        rows = sorted({row["usr"]: same_text(row["key"]) for row in facts.index_types}.items())
        names = [usr for usr, _ in rows]
        depth = {}
        for function, usrs in facts.function_usrs.items():
            for start in usrs:
                place = bisect.bisect_right(names, start)
                while place < len(names) and names[place].startswith(start):
                    if len(start) > depth.get(names[place], (0, ""))[0]:
                        depth[names[place]] = (len(start), nfc(function))
                    place += 1
        keys = dict(rows)
        claimed = defaultdict(list)
        for usr, (_, function) in depth.items():
            if keys[usr] + (function,) in wanted:
                claimed[(keys[usr], function)].append(usr)
        return {usrs[0]: claim for claim, usrs in claimed.items() if len(usrs) == 1}

    def key_of(self, identity):
        """A syntax type's key: M7's three parts and the kind class, and its
        function when both sides name it."""
        same = same_text(identity)
        return same if same[4] and (same[:4], same[4]) in self.functions_named else same[:4]

    def index_key(self, key, usr):
        """The same of an index type's three parts and USR."""
        named = self.named_locals.get(usr)
        return same_text(key) + ((named[1],) if named else ())

    def shared(self, key):
        return len(self.syntax_holders.get(key, [])) > 1 or len(self.index_holders.get(key, ())) > 1

    def endpoint(self, key):
        """Design 6.6's endpoint for a key (readings 77, 78), in the key's one
        spelling (erratum E14)."""
        module, path, file, kind_class = self.spellings.get(key, key[:4])
        out = {"module": module, "typePath": path, "typeFile": file, "kindClass": kind_class}
        holders = self.syntax_holders.get(key, [])
        count = max(len(holders), len(self.index_holders.get(key, ())))
        if len(holders) == 1 and holders[0]["localTo"]:
            out["localTo"] = holders[0]["spelled"][4]
        if count > 1:
            out["sharedBy"] = count
        return out

    def parts(self, key):
        endpoint = self.endpoint(key)
        return [endpoint.get(name, "") for name in ("module", "typePath", "typeFile", "kindClass", "localTo")]

    def primary_record(self, holder):
        """The syntax type's primary type record: the record (not an
        extension, and isLocal exactly when the type has a localTo) at its
        stored file and line named as its path, or, when none is, whose last
        name component is its path's; the leftmost either way (design 2.3:
        `file`, `line` are the primary record's; 3.4: a local type joins
        local records; 6.3's errata E11 and E12)."""
        module, path = holder["identity"][0], holder["identity"][1]
        last = path_components(path)[-1]
        found = [record for record in self.records_at.get((module, holder["file"], holder["line"]), [])
                 if record.get("kind") != "extension" and path_components(record["name"])[-1] == last
                 and bool(record.get("isLocal")) == bool(holder["localTo"])]
        found.sort(key=lambda record: (record["name"] != path, record["range"]["start"]["column"]))
        return found[0] if found else None

    def under_if_config(self, key):
        """Rule 1's fact: a holder's primary type record, or a type record
        enclosing it, has an ifConfig."""
        if key in self.if_config_cache:
            return self.if_config_cache[key]
        answer = False
        for holder in self.syntax_holders.get(key, []):
            primary = self.primary_record(holder)
            if primary is None:
                self.problems.append(f"no primary type record for {identity_text_of(holder['identity'])} at "
                                     f"{holder['file']}:{holder['line']}")
                continue
            start = (primary["range"]["start"]["line"], primary["range"]["start"]["column"])
            end = (primary["range"]["end"]["line"], primary["range"]["end"]["column"])
            for record in [primary] + self.records_in.get(primary["file"], []):
                if not record.get("ifConfig"):
                    continue
                low = (record["range"]["start"]["line"], record["range"]["start"]["column"])
                high = (record["range"]["end"]["line"], record["range"]["end"]["column"])
                if record is primary or (low <= start and end <= high):
                    answer = True
        self.if_config_cache[key] = answer
        return answer

    def member_rules(self, key):
        """Rules 1-5 for a nominal endpoint or member (groups skip them, C4)."""
        if key[3] != "nominal":
            return []
        found = []
        indexed = key in self.index_holders
        if not indexed and self.under_if_config(key):
            found.append(KIND_NUMBER["buildConfiguration"])
        if self.is_plugin(key[0]):
            found.append(KIND_NUMBER["pluginTarget"])
        if not indexed:
            found.append(KIND_NUMBER["noIndexValue"])  # Reading 73
        if key not in self.syntax_holders:
            found.append(KIND_NUMBER["noSyntaxValue"])
        if self.shared(key):
            found.append(KIND_NUMBER["identityShared"])
        return found

    def families(self, key):
        """Rule 12's syntax nesting families of a key (reading 79), by
        outermost names without backticks (erratum E12); a local type has
        its `localTo` record's family, its rule 13 owner's, and those of the
        local types whose stored properties it is in (issue 189), and what
        each of these has in turn, one that several syntax types hold aside
        (erratum E17)."""
        found, asked, waiting = set(), {key}, [key]
        while waiting:
            current = waiting.pop()
            found.add((current[0], current[2], path_names(current[1])[0]))
            holders = self.syntax_holders.get(current, [])
            if current != key and len(holders) > 1:
                continue
            for holder in holders:
                if not holder["localTo"]:
                    continue
                record = self.function_records.get(holder["localTo"])
                if record and record[1]:
                    found.add((record[0], record[2] or "", path_names(record[1])[0]))
                around = {self.local_owners.get(holder["identity"]),
                          *self.local_surroundings.get(holder["identity"], ())} - {None} - asked
                asked |= around
                waiting += around
        return found

    def one_family(self, first, second):
        """Two keys share a family when a family of each has the same module
        and outermost name, and the same type file or one of the two empty
        (reading 79, as amended by design erratum E8)."""
        theirs = self.families(second)
        return any(mine[0] == other[0] and mine[2] == other[2] and (mine[1] == other[1] or not mine[1] or not other[1])
                   for mine in self.families(first) for other in theirs)

    # -- items

    def add(self, family, side, kind, fields, key, position=()):
        item = {"family": family, "side": side, "kind": KIND_NAME[kind]}
        item.update(fields)
        item["_key"] = key
        item["_position"] = position
        self.items.append(item)
        return item

    @staticmethod
    def item_order(item):
        return (FAMILIES.index(item["family"]), KIND_NUMBER[item["kind"]], SIDES.index(item["side"]), item["_key"],
                item["_position"])

    @staticmethod
    def texts(values):
        return tuple(nfc_order(value) for value in values)

    # -- design 6.2.1: module pairs

    def module_pairs(self):
        facts = self.facts
        self.excluded = {"selfPairs": 0, "implicitModulePairs": 0}
        syntax = {}
        for pair in facts.syntax_pairs:
            if pair["fromModule"] == pair["toModule"]:
                self.excluded["selfPairs"] += 1
            elif pair["toModule"] in IMPLICIT_MODULES:
                self.excluded["implicitModulePairs"] += 1
            else:
                syntax[(pair["fromModule"], pair["toModule"])] = pair
        index = {(edge["fromModule"], edge["toModule"]): edge for edge in facts.module_edges}
        self.agreements["modulePairs"] = len(set(syntax) & set(index))
        self.pair_items = []
        for (source, target), edge in index.items():
            if (source, target) in syntax:
                continue
            plugin = self.is_plugin(source) or self.is_plugin(target)
            kind = KIND_NUMBER["pluginTarget"] if plugin else KIND_NUMBER["reexport"] if edge["files"] == 0 else UNCLASSIFIED
            fields = {"fromModule": source, "toModule": target, "edgeKind": edge["kind"],
                      "references": edge["references"], "files": edge["files"]}
            self.pair_items.append(self.add("modulePairs", "index", kind, fields, self.texts([source, target])))
        for (source, target), pair in syntax.items():
            if (source, target) in index:
                continue
            system = (source, target) in facts.system_modules
            # Erratum E9: the index records a toolchain-implied module under
            # no branch, so rule 1 leaves such a pair to rule 8.
            implied = target in TOOLCHAIN_MODULES and target not in facts.targets
            if pair["conditionalFacts"] == pair["facts"] and not system and not implied:
                kind = KIND_NUMBER["buildConfiguration"]
            elif self.is_plugin(source) or self.is_plugin(target):
                kind = KIND_NUMBER["pluginTarget"]
            elif system or implied:
                kind = KIND_NUMBER["systemModule"]
            else:
                kind = UNCLASSIFIED
            fields = {"fromModule": source, "toModule": target, "facts": pair["facts"],
                      "conditionalFacts": pair["conditionalFacts"], "exportedFacts": pair["exportedFacts"],
                      "conditions": list(pair["conditions"]), "files": pair["files"]}
            self.pair_items.append(self.add("modulePairs", "syntax", kind, fields, self.texts([source, target])))

    # -- design 6.2.2 and 6.3.1: module values

    def index_values(self, module):
        edges = self.facts.module_edges
        out = [edge for edge in edges if edge["fromModule"] == module]
        into = [edge for edge in edges if edge["toModule"] == module and edge["kind"] == "package"]
        values = {
            "ceAll": len({edge["toModule"] for edge in out}),
            # Erratum E13: a `package` edge to a target with no Swift source
            # isn't one to a scanned target, and SwiftCodeMetrics counts those.
            "cePackage": len({edge["toModule"] for edge in out
                              if edge["kind"] == "package" and nfc(edge["toModule"]) in self.targets}),
            "caDirect": len({edge["fromModule"] for edge in into if not self.is_test(edge["fromModule"])}),
            "caTests": len({edge["fromModule"] for edge in into if self.is_test(edge["fromModule"])}),
        }
        total = values["caDirect"] + values["cePackage"]
        values["instability"] = values["cePackage"] / total if total else None
        return values

    def feeding(self, module, value):
        targets = self.facts.targets
        if value == "ceAll":
            return [item for item in self.pair_items if item["fromModule"] == module]
        if value == "cePackage":
            return [item for item in self.pair_items if item["fromModule"] == module and item["toModule"] in targets]
        wanted_test = value == "caTests"
        return [item for item in self.pair_items if item["toModule"] == module and item["fromModule"] in targets
                and self.is_test(item["fromModule"]) == wanted_test]

    @staticmethod
    def explained_by(items):
        listed = {(item["fromModule"], item["toModule"], item["side"]) for item in items}
        ordered = sorted(listed, key=lambda entry: (nfc_order(entry[0]), nfc_order(entry[1]), SIDES.index(entry[2])))
        return [{"fromModule": source, "toModule": target, "side": side} for source, target, side in ordered]

    def module_values(self):
        for module in self.facts.targets:
            stored = self.facts.syntax_values.get(module)
            if stored is None:
                self.problems.append(f"no module roll-up for target {module}")
                stored = {}
            index = self.index_values(module)
            value_items = {}
            for number, value in enumerate(CROSS_VALUES):
                mine = stored.get(value)
                theirs = index[value]
                if value == "instability":
                    equal = (mine is None and theirs is None) or (
                        mine is not None and theirs is not None and float(mine).hex() == theirs.hex())  # Their bits
                else:
                    equal = mine is not None and int(mine) == theirs
                if equal:
                    self.agreements["moduleValues"] += 1
                    continue
                if value == "instability":
                    kind, explaining = self.instability_kind(value_items)
                else:
                    kind, explaining = self.value_kind(module, value, mine, theirs)
                fields = {"module": module, "value": value, "syntax": mine, "index": theirs,
                          "explainedBy": self.explained_by(explaining) if kind != UNCLASSIFIED else []}
                item = self.add("moduleValues", None, kind, fields, self.texts([module]) + (number,))
                item["_explaining"] = explaining
                value_items[value] = item

    def value_kind(self, module, value, mine, theirs):
        feeding = self.feeding(module, value)
        if mine is None or not feeding:
            return UNCLASSIFIED, feeding
        kinds = [KIND_NUMBER[item["kind"]] for item in feeding]
        explained = (int(mine) - theirs) == (sum(item["side"] == "syntax" for item in feeding)
                                             - sum(item["side"] == "index" for item in feeding))
        if not explained or UNCLASSIFIED in kinds:
            return UNCLASSIFIED, feeding
        return min(kinds), feeding

    def instability_kind(self, value_items):
        parts = [value_items[name] for name in ("cePackage", "caDirect") if name in value_items]
        explaining = [entry for part in parts for entry in part["_explaining"]]
        kinds = [KIND_NUMBER[part["kind"]] for part in parts]
        if not parts or UNCLASSIFIED in kinds:
            return UNCLASSIFIED, explaining
        return min(kinds), explaining

    # -- design 6.2.3: type edges

    def type_edges(self):
        facts = self.facts
        self.test_edges = Counter()
        index = {}
        for row in self.edge_rows:
            if not row["mask"] & MASK_BIT["edge"]:
                continue
            if row["from"] is None:
                self.problems.append(f"a typeEdge row with bit edge has no owner ({row['fromContainer']})")
                continue
            merged = index.setdefault((row["from"], row["to"]), {"rows": 0, "mask": 0, "positions": []})
            merged["rows"] += 1
            merged["mask"] |= row["mask"]
            merged["positions"].append(row["position"])
        syntax = {}
        for edge in facts.syntax_edges:
            ends = [self.type_of.get(same_text(edge["from"])), self.type_of.get(same_text(edge["to"]))]
            if None in ends:
                self.problems.append(f"a syntax edge names a type the syntax types lack: "
                                     f"{identity_text_of(edge['from'])} -> {identity_text_of(edge['to'])}")
                continue
            if any(end["isTest"] for end in ends):
                for module in {end["spelled"][0] for end in ends if end["isTest"]}:
                    self.test_edges[module] += 1
                continue
            merged = syntax.setdefault((self.key_of(edge["from"]), self.key_of(edge["to"])), [])
            merged.append(edge)
        self.index_edges = index
        self.syntax_edges = syntax
        self.local_owners, self.local_surroundings = self.local_type_owners()
        self.local_placements = self.local_type_placements(syntax)
        self.agreements["edges"] = len(set(index) & set(syntax))
        for (source, target), merged in index.items():
            if (source, target) in syntax:
                continue
            first = first_position(merged["positions"])
            fields = {"from": self.endpoint(source), "to": self.endpoint(target), "rows": merged["rows"],
                      "mask": mask_names(merged["mask"]), "file": first[0] if first else None,
                      "line": first[1] if first else None, "column": first[2] if first else None}
            kind = self.index_edge_kind(source, target, merged["mask"])
            self.edge_items[(source, target)] = self.add(
                "edges", "index", kind, fields, self.texts(self.parts(source) + self.parts(target)), first or ())
        for (source, target), merged in syntax.items():
            if (source, target) in index:
                continue
            merged.sort(key=lambda edge: (edge["from"], edge["to"]))  # Identity order: 6.2's targetClass is the first's
            kinds = sorted({kind for edge in merged for kind in edge["kinds"]})
            alias_only = all(edge["aliasOnly"] for edge in merged)
            first = first_position([(edge["file"], edge["line"]) for edge in merged])
            fields = {"from": self.endpoint(source), "to": self.endpoint(target), "kinds": kinds,
                      "targetClass": merged[0]["targetClass"], "aliasOnly": alias_only,
                      "references": sum(edge["references"] for edge in merged),
                      "file": first[0] if first else None, "line": first[1] if first else None}
            kind = self.syntax_edge_kind(source, target, kinds, alias_only)
            # Erratum E15: what no rule explains, when every edge merged here has
            # references and each of them is in an `#if`. Where the count is
            # absent (before scan schema 13), nothing is known.
            if kind == UNCLASSIFIED and all(edge["references"] and edge["conditionalReferences"] == edge["references"]
                                            for edge in merged):
                kind = KIND_NUMBER["buildConfiguration"]
            self.edge_items[(source, target)] = self.add(
                "edges", "syntax", kind, fields, self.texts(self.parts(source) + self.parts(target)), first or ())

    def index_edge_kind(self, source, target, mask):
        found = self.member_rules(source) + self.member_rules(target)
        if source[0] != target[0]:
            found.append(KIND_NUMBER["crossModule"])
        # Erratum E17: also where the plain mentions are all abroad, beside
        # references at home that another rule reads.
        if mask & MASK_BIT["foreignTarget"] and (not mask & MASK_BIT["ownerTarget"] or (
                mask & MASK_BIT["siteForeignPlain"] and not mask & MASK_BIT["sitePlain"])):
            found.append(KIND_NUMBER["extensionPlacement"])
        if self.one_family(source, target) or mask & MASK_BIT["nested"]:
            found.append(KIND_NUMBER["nestingFamily"])
        if (source, target) in self.local_placements:
            found.append(KIND_NUMBER["localTypePlacement"])  # Member bits don't matter (reading 89)
        mention = mask & MASK_BIT["typeMention"]
        sites = mask & SITE_BITS
        if mention and sites == QUALIFIER:
            found.append(KIND_NUMBER["qualifierReference"])
        if mention and sites and not sites & ~(QUALIFIER | SIGNATURE | EXTENSION_HEAD) and sites & (
                SIGNATURE | EXTENSION_HEAD):
            found.append(KIND_NUMBER["signatureExpression"])
        if mention and sites & MASK_BIT["siteAttributeName"] and not sites & (
                MASK_BIT["sitePlain"] | MASK_BIT["siteForeignPlain"]):
            found.append(KIND_NUMBER["attributeName"])  # The other sites and members don't matter (erratum E10)
        member, member_case = mask & MASK_BIT["member"], mask & MASK_BIT["memberCase"]
        if not mention and member:
            found.append(KIND_NUMBER["inferredReceiver"])
        if not mention and not member and member_case:
            found.append(KIND_NUMBER["implicitMemberCase"])
        if mask & REFERENCE_CLASSES == MASK_BIT["implicit"]:
            found.append(KIND_NUMBER["implicitOnly"])
        return min(found) if found else UNCLASSIFIED

    @staticmethod
    def record_type(record):
        """The nominal key of the type a function record sits in, or None
        when it has no type path."""
        if not record or not record[1]:
            return None
        return (record[0], record[1], record[2] or "", "nominal")

    @staticmethod
    def record_value(record):
        """A type record by value, as the product's and the reference's
        records compare (reading 103, the audit's finding 4): its module,
        name, file, whether it is an extension, range, whether it has an
        ifConfig and whether it is local. Two records equal in these are one
        record."""
        start, end = record["range"]["start"], record["range"]["end"]
        return (record["module"], record["name"], record["file"], record.get("kind") == "extension",
                (start["line"], start["column"]), (end["line"], end["column"]), record.get("ifConfig") is not None,
                bool(record.get("isLocal")))

    def local_type_owners(self):
        """Each local nominal syntax identity's owner, the type M7 credits
        with its stored properties' mentions (reading 90, step 11's review,
        finding 1; reading 103, the audit's findings 1, 4 and 5); holders of
        one identity that disagree give it none. Records are compared by
        value, not by object. Beside them, the type around each one that
        isn't its owner, and those around that one by its stored properties
        (issue 189)."""
        records_in = defaultdict(set)
        for record in self.type_records:
            records_in[(record["module"], record["file"])].add(self.record_value(record))
        primaries, standing, scopes = {}, defaultdict(set), defaultdict(list)
        nominals = set()
        for holder in self.syntax_types:
            if holder["key"][3] != "nominal":
                continue
            if not holder["localTo"]:
                nominals.add(holder["key"])
            primary = self.primary_record(holder)
            if primary is not None:
                primaries[id(holder)] = self.record_value(primary)
                standing[self.record_value(primary)].add(holder["key"])
            if holder["localTo"]:
                scopes[holder["localTo"]].append(holder)
        places = (records_in, primaries, standing, scopes, nominals)
        answers = defaultdict(set)
        for holders in scopes.values():
            for holder in holders:
                answers[holder["identity"]].add(self.local_owner(holder, places))
        parts = [{identity: {pair[part] for pair in found} for identity, found in answers.items()} for part in (0, 1)]
        return tuple({identity: next(iter(found)) for identity, found in part.items()
                      if len(found) == 1 and None not in found} for part in parts)

    @staticmethod
    def extended_type(value, nominals):
        """Reading 103's step 4: the type the extension record `value` (a
        record_value) names in its own module: the non-local nominal key
        with its module, its name as path and its file as type file, else
        with type file ''; None when neither is a syntax type's key."""
        module, name, file = value[0], value[1], value[2]
        for type_file in (file, ""):
            if (module, name, type_file, "nominal") in nominals:
                return (module, name, type_file, "nominal")
        return None

    @staticmethod
    def in_stored_property(local_to):
        """Whether the last part of `local_to` is a stored property's
        initial value or attributes, not a type's own attributes or an enum
        case's default value (issue 189). A name in backticks may hold any
        of these signs, so it doesn't count."""
        last = re.sub("`[^`]*`", "", local_to).rsplit(" / ", 1)[-1]
        return " = <initializer>" in last or " <attributes>" in last

    def outermost_at_top_level(self, holder, places):
        """For a local syntax type in top-level code or in a global's initial
        value or attributes, in no function and no type but those it is
        nested in: the key of the outermost of these, or its own, the only
        type M7 has to credit (issue 189). Else None."""
        _, primaries, _, scopes, _ = places
        scope = re.sub("`[^`]*`", "", holder["localTo"])
        own = primaries.get(id(holder))
        if (own is None or " / " in scope or self.innermost_records(holder, places)
                or not (self.in_stored_property(scope) or "::<top-level code>" in scope)):
            return None
        nest = [(primaries[id(other)], other["key"]) for other in scopes[holder["localTo"]]
                if other["identity"][0] == holder["identity"][0] and id(other) in primaries]
        nest = [(value, key) for value, key in nest if value[2] == own[2] and value[4] <= own[4] and own[5] <= value[5]]
        first = min(value[4] for value, _ in nest)
        keys = {key for value, key in nest if value[4] == first}
        return next(iter(keys)) if len(keys) == 1 else None

    @staticmethod
    def innermost_records(holder, places):
        """Step 2 of local_owner: the innermost type records (one range) of
        `holder`'s module and file that hold its primary type record, leaving
        out the primary records of the syntax types with its `localTo`."""
        records_in, primaries, _, scopes, _ = places
        primary = primaries.get(id(holder))
        if primary is None:
            return []
        module = holder["identity"][0]
        path = {primaries[id(other)] for other in scopes[holder["localTo"]]
                if other["identity"][0] == module and id(other) in primaries}
        low, high = primary[4], primary[5]
        around = [item for item in records_in[(module, primary[2])]
                  if item not in path and item[4] <= low and high <= item[5]]
        if not around:
            return []
        first = max(item[4] for item in around)
        last = min(item[5] for item in around if item[4] == first)
        return [item for item in around if (item[4], item[5]) == (first, last)]

    def local_owner(self, holder, places, inside=()):
        """Readings 90 and 103: the owner of the local syntax type `holder`,
        or None, and the local types around it by a stored property.
        (1) Its `localTo` record's type, when the record has a type path.
        (2) Else the innermost type records (one range) of its module and
        file that hold its primary type record, leaving out the primary
        records of the syntax types with its `localTo` (its own path): when
        a type's record is among them, the one key whose holders stand on
        those records, or None; but a local type whose stored property
        declares `holder` gives its own owner, since M7 has no record of it
        to count from, or itself when (5) finds none (issue 189). (3) Else
        (an extension's record, or none) the first record up the `localTo` record's parentKey chain with a
        type path. (4) Else, when those innermost records are an
        extension's, the one type they name in the module (extended_type),
        as M7 credits an extension's head; None when they name none or two
        (another module's type, an external type). (5) Else, at the top
        level, the outermost local type it is nested in (issue 189). (6)
        Else None, as for a free function. Records are compared by value (reading 103)."""
        _, primaries, standing, scopes, nominals = places
        scope = holder["localTo"]
        record = self.function_records.get(scope)
        owner = self.record_type(record)
        if owner is not None:
            return owner, frozenset()
        innermost = self.innermost_records(holder, places)
        types = [item for item in innermost if not item[3]]
        if types:
            keys = set().union(*(standing.get(item, set()) for item in types))
            if len(keys) != 1:
                return None, frozenset()
            key = next(iter(keys))
            around = [other for others in scopes.values() for other in others if primaries.get(id(other)) in types]
            if not around or not self.in_stored_property(scope):
                return key, frozenset()
            inside = (*inside, id(holder))
            owners, surrounding = set(), {key}
            for other in around:
                if id(other) in inside:
                    owners.add(None)
                    continue
                owner, further = self.local_owner(other, places, inside)
                owners.add(owner or self.outermost_at_top_level(other, places))
                surrounding |= further
            return (next(iter(owners)) if len(owners) == 1 else None), frozenset(surrounding)
        seen = {scope}
        parent = record[3] if record else None
        while parent is not None and parent not in seen:
            seen.add(parent)
            outer = self.function_records.get(parent)
            if outer is None:
                break
            owner = self.record_type(outer)
            if owner is not None:
                return owner, frozenset()
            parent = outer[3]
        named = {self.extended_type(item, nominals) for item in innermost} - {None}
        if len(named) == 1:
            return next(iter(named)), frozenset()
        outermost = self.outermost_at_top_level(holder, places)
        return (None if outermost == holder["key"] else outermost), frozenset()

    def local_type_placements(self, syntax):
        """The pairs (A, B) for which a production syntax edge L -> B exists,
        by full identity before design 6.2's merge, from a local type L whose
        owner is A (readings 90, 103): the index-only edges A -> B that
        `localTypePlacement` explains (Docs/m7b-decisions.md, 2026-12-10;
        design 9.1 erratum E5; reading 89). Where the index has L -> B too,
        only an A -> B with a mention L's declaration can hold (erratum
        E17)."""
        found = set()
        for edges in syntax.values():
            for edge in edges:
                if edge["from"][3] != "nominal":
                    continue
                owner = self.local_owners.get(same_text(edge["from"]))
                if owner is None:
                    continue
                target = self.key_of(edge["to"])
                placed = self.index_edges.get((owner, target))
                if (self.key_of(edge["from"]), target) in self.index_edges and placed is not None and not (
                        placed["mask"] & DECLARATION_SITES):
                    continue
                found.add((owner, target))
        return found

    def local_twin(self, source, target):
        """The syntax-side twin of `localTypePlacement`: the source key isn't
        shared, its one holder is a local type L, and an index edge to the
        same target exists from L's owner (readings 89, 90, 103)."""
        holders = self.syntax_holders.get(source, [])
        if self.shared(source) or len(holders) != 1:
            return False
        owner = self.local_owners.get(holders[0]["identity"])
        return owner is not None and (owner, target) in self.index_edges

    @staticmethod
    def encloses(outer, inner):
        """Whether the nominal key `outer` strictly encloses `inner`
        (`typealiasExpansion`'s rule, as amended by design errata E8 and
        E12: names compare without backticks)."""
        names, inner_names = path_names(outer[1]), path_names(inner[1])
        return (outer[3] == "nominal" and outer[0] == inner[0] and len(names) < len(inner_names)
                and inner_names[:len(names)] == names and (not outer[2] or outer[2] == inner[2]))

    def syntax_edge_kind(self, source, target, kinds, alias_only):
        found = self.member_rules(source) + self.member_rules(target)
        if source[3] == "extensionGroup":
            found.append(KIND_NUMBER["extensionPlacement"])
        if self.local_twin(source, target):
            found.append(KIND_NUMBER["localTypePlacement"])
        enclosing_alias = any(pair[1] == target and self.encloses(pair[0], source)
                              and any("typealias" in edge["kinds"] for edge in edges)
                              for pair, edges in self.syntax_edges.items())
        if "typealias" in kinds or alias_only or enclosing_alias:
            found.append(KIND_NUMBER["typealiasExpansion"])
        return min(found) if found else UNCLASSIFIED

    # -- design 6.2.4 and 6.3.1: caWithinModule referrers

    def referrers(self):
        syntax = defaultdict(set)
        for source, target in self.syntax_edges:
            syntax[target].add(source)
        index = defaultdict(dict)
        for row in self.edge_rows:
            if not row["mask"] & MASK_BIT["sameTarget"]:
                continue
            container = row["fromContainer"]
            referrer = ("owner", row["from"]) if row["from"] is not None else ("container", nfc(container))
            merged = index[row["to"]].setdefault(referrer, {"mask": 0, "positions": [], "spelled": container})
            merged["mask"] |= row["mask"]
            merged["positions"].append(row["position"])
            if container is not None:  # Erratum E14: the first spelling by code points
                merged["spelled"] = min(merged["spelled"], container)
        types = {holder["key"] for holder in self.syntax_types
                 if holder["key"][3] == "nominal" and not holder["isTest"]} | set(self.index_holders)
        for target in types:
            owners = {referrer[1] for referrer in index.get(target, {}) if referrer[0] == "owner"}
            self.agreements["referrers"] += len(syntax.get(target, set()) & owners)
            for referrer, merged in index.get(target, {}).items():
                if referrer[0] == "owner" and referrer[1] in syntax.get(target, set()):
                    continue
                first = first_position(merged["positions"])
                fields = {"to": self.endpoint(target), "mask": mask_names(merged["mask"]),
                          "file": first[0] if first else None, "line": first[1] if first else None,
                          "column": first[2] if first else None}
                if referrer[0] == "owner":
                    fields["from"] = self.endpoint(referrer[1])
                    key = self.parts(target) + self.parts(referrer[1])
                else:
                    fields["fromContainer"] = merged["spelled"]
                    key = self.parts(target) + [merged["spelled"]]
                kind = self.index_referrer_kind(target, referrer, merged["mask"])
                self.add("referrers", "index", kind, fields, self.texts(key), first or ())
            for source in syntax.get(target, set()) - owners:
                fields = {"to": self.endpoint(target), "from": self.endpoint(source)}
                kind = self.syntax_referrer_kind(target, source)
                self.add("referrers", "syntax", kind, fields, self.texts(self.parts(target) + self.parts(source)))

    def index_referrer_kind(self, target, referrer, mask):
        found = self.member_rules(target)
        if referrer[0] == "owner":
            source = referrer[1]
            found += self.member_rules(source)
            if source[0] != target[0]:
                found.append(KIND_NUMBER["crossModule"])
            if self.one_family(source, target):
                found.append(KIND_NUMBER["nestingFamily"])
            edge = self.edge_items.get((source, target))
            if edge is not None:
                found.append(KIND_NUMBER[edge["kind"]])
        else:
            found.append(KIND_NUMBER["ownerlessReferrer"])
        if mask & MASK_BIT["nested"]:
            found.append(KIND_NUMBER["nestingFamily"])
        return min(found) if found else UNCLASSIFIED

    def syntax_referrer_kind(self, target, source):
        found = self.member_rules(target)
        if found:
            return min(found)
        if source[3] == "extensionGroup":
            return KIND_NUMBER["extensionPlacement"]
        edge = self.edge_items.get((source, target))
        if edge is not None and edge["side"] == "syntax":
            return KIND_NUMBER[edge["kind"]]
        return UNCLASSIFIED

    # -- design 6.2.5 and 6.3.1: cycles

    def cycles(self):
        index_cycles = defaultdict(set)
        for row in self.index_rows:
            if row["cycle"] is not None:
                index_cycles[row["cycle"]].add(row["key"])
        cycles = [("index", frozenset(members)) for _, members in sorted(index_cycles.items())]
        for members in self.facts.syntax_cycles:
            ends = [self.type_of.get(same_text(identity)) for identity in members]
            if None in ends:
                self.problems.append("a syntax cycle names a type the syntax types lack")
                continue
            if any(end["isTest"] for end in ends):
                continue  # Reading 80
            cycles.append(("syntax", frozenset(self.key_of(identity) for identity in members)))
        cycles = list(dict.fromkeys(cycles))  # Design 6.2: facts under one key are merged, so equal member sets are one
        parent = list(range(len(cycles)))

        def root(number):
            while parent[number] != number:
                parent[number] = parent[parent[number]]
                number = parent[number]
            return number

        holding = defaultdict(lambda: {"index": [], "syntax": []})
        for number, (side, members) in enumerate(cycles):
            for key in members:
                holding[key][side].append(number)
        for sides in holding.values():
            for first in sides["index"]:
                for second in sides["syntax"]:
                    parent[root(first)] = root(second)
        groups = defaultdict(list)
        for number in range(len(cycles)):
            groups[root(number)].append(number)
        for members in groups.values():
            self.cycle_group([cycles[number] for number in members])

    def members_order(self, members):
        return sorted(members, key=lambda key: self.texts(self.parts(key)))

    def cycle_key(self, members):
        ordered = self.members_order(members)
        return self.texts(self.parts(ordered[0])) + (len(ordered),) + tuple(
            self.texts(self.parts(key)) for key in ordered)

    def cycle_group(self, group):
        sets = {"index": [members for side, members in group if side == "index"],
                "syntax": [members for side, members in group if side == "syntax"]}
        self.agreements["cycles"] += len(set(sets["index"]) & set(sets["syntax"]))
        everyone = frozenset().union(*[members for _, members in group])
        inside = {pair: item for pair, item in self.edge_items.items() if pair[0] in everyone and pair[1] in everyone}
        for side, members in group:
            other = "syntax" if side == "index" else "index"
            if members in sets[other]:
                continue
            overlapping = sorted(sets[other], key=self.cycle_key)
            fields = {"members": [self.endpoint(key) for key in self.members_order(members)],
                      "overlapping": [[self.endpoint(key) for key in self.members_order(cycle)]
                                      for cycle in overlapping]}
            kind = self.cycle_kind(side, members, everyone, inside, sets)
            self.add("cycles", side, kind, fields, self.cycle_key(members))

    def cycle_kind(self, side, members, everyone, inside, sets):
        found = []
        if side == "index" and len({key[0] for key in members}) > 1:
            found.append(KIND_NUMBER["crossModuleCycle"])
        for key in everyone:
            rules = self.member_rules(key)
            found += rules
            counterpart = key in self.syntax_holders and key in self.index_holders
            if not counterpart and not rules:
                return UNCLASSIFIED
        kinds = [KIND_NUMBER[item["kind"]] for item in inside.values()]
        if UNCLASSIFIED in kinds:
            return UNCLASSIFIED
        found += kinds
        if not any(self.shared(key) for key in everyone):
            both = [pair for pair in self.index_edges if pair in self.syntax_edges
                    and pair[0] in everyone and pair[1] in everyone]
            index_only = [pair for pair, item in inside.items() if item["side"] == "index"]
            syntax_only = [pair for pair, item in inside.items() if item["side"] == "syntax"]
            if strongly_connected(everyone, both + index_only) != set(sets["index"]):
                return UNCLASSIFIED
            if strongly_connected(everyone, both + syntax_only) != set(sets["syntax"]):
                return UNCLASSIFIED
        return min(found) if found else UNCLASSIFIED

    # -- design 6.2.3: test modules

    def test_modules(self):
        for module, count in self.test_edges.items():
            self.add("testModules", "syntax", KIND_NUMBER["testScope"], {"module": module, "syntaxEdges": count}, self.texts([module]))

    # -- the block

    def block(self):
        """The crossCheck block as design 6.6 shapes it, without
        `noIndexCounterpart` (reading 75)."""
        if self.not_compared is not None:
            return {"notCompared": self.not_compared, "agreements": [], "excluded": None, "counts": [],
                    "countsBySide": [], "notProducedInM7b": NOT_PRODUCED, "items": []}
        kinds = Counter(item["kind"] for item in self.items)
        by_side = Counter((item["kind"], item["family"], item["side"]) for item in self.items)
        sides = sorted(by_side, key=lambda entry: (KIND_NUMBER[entry[0]], FAMILIES.index(entry[1]),
                                                   SIDES.index(entry[2])))
        return {
            "notCompared": None,
            "agreements": [{"family": family, "count": self.agreements[family]} for family in AGREEMENT_FAMILIES],
            "excluded": self.excluded,
            "counts": [{"kind": kind, "count": kinds[kind]} for kind in PRODUCED_KINDS],
            "countsBySide": [{"kind": kind, "family": family, "side": side, "count": by_side[(kind, family, side)]}
                             for kind, family, side in sides],
            "notProducedInM7b": NOT_PRODUCED,
            "items": [public_item(item) for item in self.items],
        }


def identity_text_of(identity):
    module, path, file, kind_class, local_to = identity
    return (f"{module}.{path}" + (f" @ {file}" if file else "") + (" (group)" if kind_class == "extensionGroup" else "")
            + (f" local to {local_to}" if local_to else ""))


def public_item(item):
    return {key: value for key, value in item.items() if not key.startswith("_")}


def normalized_cross(value):
    """Reading 81: a null field reads as absent, and an endpoint's absent
    typeFile as ''."""
    if isinstance(value, dict):
        out = {key: normalized_cross(inner) for key, inner in value.items() if inner is not None}
        if "kindClass" in out and "typePath" in out:
            out.setdefault("typeFile", "")
        return out
    if isinstance(value, list):
        return [normalized_cross(inner) for inner in value]
    return value


def describe_cross_item(item):
    def name(endpoint):
        if not isinstance(endpoint, dict):
            return repr(endpoint)
        return f"{endpoint.get('module')}::{endpoint.get('typePath')}" + (
            f" ({endpoint['typeFile']})" if endpoint.get("typeFile") else "") + (
            " (extension group)" if endpoint.get("kindClass") == "extensionGroup" else "") + (
            f" [shared by {endpoint['sharedBy']}]" if endpoint.get("sharedBy") else "")
    family = item.get("family")
    head = f"{family}/{item.get('side')} {item.get('kind')}: "
    if family == "modulePairs":
        return head + f"{item.get('fromModule')} -> {item.get('toModule')}"
    if family == "moduleValues":
        return head + f"{item.get('module')} {item.get('value')} syntax {item.get('syntax')} index {item.get('index')}"
    if family in ("edges", "referrers"):
        source = name(item["from"]) if item.get("from") else f"container {item.get('fromContainer')}"
        where = f" at {item['file']}:{item.get('line')}" if item.get("file") else ""
        extra = f" mask {','.join(item['mask'])}" if item.get("mask") else (
            f" kinds {','.join(item['kinds'])}" if item.get("kinds") else "")
        return head + f"{source} -> {name(item.get('to'))}{extra}{where}"
    if family == "cycles":
        return head + "{" + ", ".join(name(member) for member in item.get("members", [])) + "}"
    return head + f"{item.get('module')} ({item.get('syntaxEdges')} syntax edges)"


def cross_identity(item):
    """An item's identity for matching: family, side and its key fields."""
    family = item.get("family")
    def key(endpoint):
        if not isinstance(endpoint, dict):
            return None
        return (endpoint.get("module"), endpoint.get("typePath"), endpoint.get("typeFile") or "",
                endpoint.get("kindClass"))
    if family == "modulePairs":
        fields = (item.get("fromModule"), item.get("toModule"))
    elif family == "moduleValues":
        fields = (item.get("module"), item.get("value"))
    elif family in ("edges", "referrers"):
        fields = (key(item.get("from")), item.get("fromContainer"), key(item.get("to")))
    elif family == "cycles":
        fields = tuple(sorted(key(member) for member in item.get("members", [])))
    else:
        fields = (item.get("module"),)
    return (family, item.get("side"), json.dumps(fields))


def check_cross_shape(verdict, theirs):
    """The block's shape against design 6.6, and its counts against its
    own items."""
    verdict.section("the crossCheck block's shape (design 6.6)")
    problems = []
    expected = {"notCompared", "agreements", "excluded", "counts", "countsBySide", "notProducedInM7b", "items",
                "noIndexCounterpart"}
    present = set(theirs)
    if present != expected:
        problems.append(f"keys {sorted(present)}, design {sorted(expected)}")
    verdict.result("the block holds exactly design 6.6's keys", not problems, "; ".join(problems))
    verdict.result("notProducedInM7b is design 6.6's list, in list order", theirs.get("notProducedInM7b") ==
                   NOT_PRODUCED, json.dumps(theirs.get("notProducedInM7b")))
    listed = theirs.get("noIndexCounterpart")
    fine = (isinstance(listed, list) and listed and all(isinstance(name, str) and name for name in listed)
            and len(set(listed)) == len(listed) and listed[0] == "fanOut")
    verdict.result("noIndexCounterpart is a list of distinct names led by fanOut (design 6.4, 6.6; reading 75)",
                   bool(fine), f"{len(listed) if isinstance(listed, list) else listed!r} names")
    if isinstance(listed, list):
        verdict.info("noIndexCounterpart: " + ", ".join(map(str, listed)))
    items = theirs.get("items") or []
    loose = []
    for number, item in enumerate(items):
        family, side = item.get("family"), item.get("side")
        allowed = ITEM_FIELDS.get((family, side))
        if allowed is None:
            loose.append(f"items[{number}]: family {family!r} with side {side!r}")
            continue
        if item.get("kind") not in PRODUCED_KINDS:
            loose.append(f"items[{number}]: kind {item.get('kind')!r} isn't one M7b produces")
        extra = set(item) - allowed - {"family", "kind", "side"}
        if extra:
            loose.append(f"items[{number}] ({family}/{side}): fields {sorted(extra)} outside design 6.6's table")
        missing = allowed - set(item)
        if (family, side) == ("referrers", "index"):  # One of the two, never both
            referrer = {"from", "fromContainer"} & set(item)
            missing = missing - {"from", "fromContainer"} if len(referrer) == 1 else missing | {"from", "fromContainer"}
        if missing:
            loose.append(f"items[{number}] ({family}/{side}): fields {sorted(missing)} of design 6.6's table missing")
        for name in ("from", "to"):
            if isinstance(item.get(name), dict) and set(item[name]) - ENDPOINT_FIELDS:
                loose.append(f"items[{number}].{name}: endpoint fields {sorted(set(item[name]) - ENDPOINT_FIELDS)}")
    verdict.result("every item has a (family, side) of design 6.6, a produced kind and its table's fields alone",
                   not loose, f"{len(loose)} problems" if loose else f"{len(items)} items")
    verdict.listing(loose)
    if theirs.get("notCompared") is None:
        kinds = Counter(item.get("kind") for item in items)
        counts = [{"kind": kind, "count": kinds[kind]} for kind in PRODUCED_KINDS]
        verdict.result("counts lists every produced kind in list order, zeros included, and tallies the items",
                       theirs.get("counts") == counts, "")
        by_side = Counter((item.get("kind"), item.get("family"), item.get("side")) for item in items)
        order = sorted(by_side, key=lambda entry: (KIND_NUMBER.get(entry[0], 99), FAMILIES.index(entry[1])
                                                   if entry[1] in FAMILIES else 99,
                                                   SIDES.index(entry[2]) if entry[2] in SIDES else 9))
        wanted = [{"kind": kind, "family": family, "side": side, "count": by_side[(kind, family, side)]}
                  for kind, family, side in order]
        verdict.result("countsBySide tallies the items (non-zero only), in kind, family, side order",
                       theirs.get("countsBySide") == wanted, "")


def compare_cross(verdict, title, theirs, mine):
    """Design 10.3: item for item, field for field, and the summaries."""
    verdict.section(f"crossCheck against {title} (design 10.3)")
    verdict.result("notCompared", theirs.get("notCompared") == mine["notCompared"],
                   f"theirs {json.dumps(theirs.get('notCompared'))}, mine {json.dumps(mine['notCompared'])}")
    for name in ("excluded", "agreements", "counts", "countsBySide"):
        same = normalized_cross(theirs.get(name)) == normalized_cross(mine[name])
        verdict.result(name, same, "" if same else f"theirs {json.dumps(theirs.get(name))}, "
                                                   f"mine {json.dumps(mine[name])}")
    their_items = [normalized_cross(item) for item in theirs.get("items") or []]
    my_items = [normalized_cross(item) for item in mine["items"]]
    theirs_by = defaultdict(list)
    for item in their_items:
        theirs_by[cross_identity(item)].append(item)
    mine_by = defaultdict(list)
    for item in my_items:
        mine_by[cross_identity(item)].append(item)
    for family in FAMILIES:
        missing = [item for identity, items in mine_by.items() if identity[0] == family
                   for item in items[len(theirs_by.get(identity, [])):]]
        extra = [item for identity, items in theirs_by.items() if identity[0] == family
                 for item in items[len(mine_by.get(identity, [])):]]
        differing = []
        for identity, items in mine_by.items():
            if identity[0] != family:
                continue
            for mine_item, their_item in zip(items, theirs_by.get(identity, [])):
                if mine_item != their_item:
                    out = []
                    json_differences(their_item, mine_item, "", out)
                    differing.append(f"{describe_cross_item(mine_item)}: " + "; ".join(
                        line.replace("stored report", "theirs").replace("scan JSON", "mine") for line in out))
        count = sum(len(items) for identity, items in mine_by.items() if identity[0] == family)
        ok = not missing and not extra and not differing
        verdict.result(f"{family} items equal", ok, f"{count} mine" if ok else
                       f"{len(missing)} only mine, {len(extra)} only theirs, {len(differing)} differ")
        verdict.listing([f"only mine: {describe_cross_item(item)}" for item in missing]
                        + [f"only theirs: {describe_cross_item(item)}" for item in extra] + differing)
    def text(item):
        return json.dumps(item, sort_keys=True)
    if sorted(map(text, their_items)) == sorted(map(text, my_items)):
        first = next((number for number, (one, other) in enumerate(zip(their_items, my_items)) if one != other), None)
        verdict.result("items in design 6.7's order", first is None,
                       "" if first is None else f"first difference at items[{first}]: theirs "
                       f"{describe_cross_item(their_items[first])}, mine {describe_cross_item(my_items[first])}")


def tally_cross(verdict, model, mine):
    verdict.section("tally (information; design 10.4 step 3's counts per kind)")
    if model.not_compared is not None:
        verdict.info(f"not compared: {model.not_compared['reason']}: {model.not_compared['text']}")
        return
    verdict.info("agreements: " + ", ".join(f"{entry['family']} {entry['count']}" for entry in mine["agreements"]))
    verdict.info(f"excluded: self pairs {mine['excluded']['selfPairs']}, implicit-module pairs "
                 f"{mine['excluded']['implicitModulePairs']}")
    for entry in mine["countsBySide"]:
        verdict.info(f"{entry['kind']:>20} ({KIND_GROUP[entry['kind']]})  {entry['family']:<12} "
                     f"{str(entry['side']):<6} {entry['count']}")
    verdict.info(f"items: {len(mine['items'])}; unclassified: "
                 f"{sum(1 for item in mine['items'] if item['kind'] == 'unclassified')}")
    by_kind = defaultdict(list)
    for item in mine["items"]:
        by_kind[item["kind"]].append(item)
    for kind in PRODUCED_KINDS:
        if kind in by_kind and kind != "unclassified":
            verdict.info(f"examples of {kind}:")
            for item in by_kind[kind][:3]:
                verdict.info(f"    {describe_cross_item(item)}")
    unclassified = by_kind.get("unclassified", [])
    verdict.result("no item is unclassified (design 10.4 step 3; information here, the gate is there)",
                   True, f"{len(unclassified)} unclassified" if unclassified else "none")
    verdict.listing(describe_cross_item(item) for item in unclassified)
    if model.facts.usr_reasons:
        verdict.info("records without a USR, by usrReason (reading 76): " + ", ".join(
            f"{reason} {count}" for reason, count in sorted(model.facts.usr_reasons.items())))


def mode_crosscheck(args):
    scan = read_scan(args.scan)
    verdict = Verdict(args.all)
    print(f"coupling-check crosscheck: {scan.get('package')}, scan JSON {args.scan}"
          + (f", store {args.store}" if args.store else ""))
    database = snapshot = None
    if args.store:
        if not os.path.isfile(args.store):
            fail(f"no store at {args.store}")
        try:
            database = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
        except sqlite3.Error as error:
            fail(f"the store {args.store} doesn't open: {error}")
        snapshot = pick_snapshot(verdict, database, scan, args.snapshot)
    try:
        if database is not None and snapshot is not None and args.inputs != "json":
            facts = facts_from_store(database, snapshot)
        else:
            facts = facts_from_scan(scan)
        model = CrossModel(facts)
        mine = model.block()
        verdict.section(f"inputs: {facts.source}")
        verdict.info(f"{len(facts.targets)} targets, {len(facts.syntax_types)} syntax types, "
                     f"{len(facts.syntax_edges)} syntax edges, {len(facts.syntax_cycles)} syntax cycles, "
                     f"{len(facts.syntax_pairs)} syntax module pairs; {len(facts.index_types)} typeIndex rows, "
                     f"{len(facts.type_edges)} typeEdge rows, {len(facts.system_modules)} system modules, "
                     f"{len(facts.module_edges)} module edges; {len(facts.type_records)} type records")
        verdict.result("the inputs read and hang together", not model.problems,
                       f"{len(model.problems)} problems" if model.problems else "")
        verdict.listing(model.problems)
        block = (scan.get("syntaxCoupling") or {}).get("crossCheck")
        if block is None:
            verdict.result("the scan JSON holds syntaxCoupling.crossCheck (design 6.6)", False, "absent")
        elif (block.get("notCompared") or {}).get("reason") == "notBuilt":
            verdict.result("crossCheck is built (not the step-4 placeholder notBuilt)", False,
                           "a scan before step 7's product code: compared with nothing")
        else:
            check_cross_shape(verdict, block)
            compare_cross(verdict, "the scan JSON", block, mine)
        if database is not None and snapshot is not None:
            report, detail = stored_report(database, snapshot)
            stored = ((report or {}).get("syntaxCoupling") or {}).get("crossCheck")
            if report is None or stored is None:
                verdict.result("the stored report holds syntaxCoupling.crossCheck", False, detail)
            elif (stored.get("notCompared") or {}).get("reason") == "notBuilt":
                verdict.result("the stored crossCheck is built (not the step-4 placeholder notBuilt)", False,
                               "a store written before step 7's product code")
            else:
                compare_cross(verdict, "the stored report blob", stored, mine)
                verdict.result("the stored blob's noIndexCounterpart equals the scan JSON's",
                               block is None or stored.get("noIndexCounterpart") == block.get("noIndexCounterpart"))
        tally_cross(verdict, model, mine)
        if args.write_items:
            with open(args.write_items, "w", encoding="utf-8") as handle:
                json.dump(mine, handle, indent=1, sort_keys=True, ensure_ascii=False)
                handle.write("\n")
    except sqlite3.Error as error:
        verdict.result("the store reads", False, str(error))
    finally:
        if database is not None:
            database.close()
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: crosscheck")
    return 1 if verdict.failed else 0


# --------------------------------------------------------------------------
# Step 8a: the diff mode (design 8.1-8.4, 10.3; PRD 6.6)
#
# Inputs this mode trusts: the store's rows for the two snapshots
# (`snapshot`, the `swiftstats` `collectorRun`, `function` with its 25 v7
# columns, `syntaxType`, `rollupMetric`) and each one's stored report blob,
# read only for `metrics.couplingDefinition` (design 4 and 7.2: a snapshot
# holds `syntaxCoupling` exactly when it is set). From the diff JSON it
# trusts only `families[]`, and only to pair the records of a family the
# diff matched under another key or among colliding keys: that matching is
# PRD 6.6's rules 1-5 (M2, M7), not M7b's (reading 92). Everything else -
# whether `swiftstats` compares, each record's coupling deltas and their
# directions, the per-type pairing, deltas, facts, statuses and order, the
# "predates M7b" texts and the `coupling.*` roll-up deltas' values and
# directions - is re-derived here from the rows and compared with the diff
# JSON. The roll-up values themselves are not re-derived (reading 100).

LOWER = "lower-is-better"
NEUTRAL = "neutral"
# Design 8.1: the per-function metrics diff gains, each a v7 `function`
# column of the same name, with its direction.
FUNCTION_DIFF_METRICS = [
    ("fanOut", LOWER),
    ("fanOutImplicitMember", NEUTRAL),
    ("fanOutChained", NEUTRAL),
    ("distinctBaseNames", NEUTRAL),
    ("macroExpansions", NEUTRAL),
    ("defaultedParameters", LOWER),
    ("variadicParameters", LOWER),
    ("inoutParameters", LOWER),
    ("closureParameters", LOWER),
    ("escapingClosureParameters", LOWER),
    ("globalRefs", NEUTRAL),
    ("mutableGlobalRefs", LOWER),
    ("staticRefs", NEUTRAL),
    ("mutableStaticRefs", LOWER),
    ("singletonRefs", LOWER),
]
FUNCTION_DIFF_NAMES = {name for name, _ in FUNCTION_DIFF_METRICS}
# Design 8.1: the other v7 columns are never per-function metrics (the
# byReceiver split isn't diffed; the status and the names aren't numbers).
FUNCTION_NOT_DIFFED = [name for name, _ in STORE_COLUMNS if name not in FUNCTION_DIFF_NAMES]
# Design 8.2's table, in its order.
TYPE_DIFF_METRICS = [
    ("nom", LOWER),
    ("wmcCognitive", LOWER),
    ("wmcDecisions", LOWER),
    ("lcom4", LOWER),
    ("ceTotal", LOWER),
    ("inCycle", LOWER),
    ("caWithinModule", NEUTRAL),
    ("ceFamily", NEUTRAL),
    ("noa", NEUTRAL),
    ("unresolvedTypeRefs", NEUTRAL),
]
TYPE_DELTA_KEYS = {"identity", "status", "metrics", "facts"}
METRIC_DELTA_KEYS = {"metric", "before", "after", "direction"}
# Design 8.3: the roll-up names (as RollupMetrics flattens them, reading 99)
# and their directions. A distribution's fields are the existing ones
# (`count`, `total`, `min`, `median`, `p90`, `max`); its "size fields" are
# all but `count`.
DISTRIBUTION_FIELDS = ["count", "total", "min", "median", "p90", "max"]
SIZE_FIELDS = {"total", "min", "median", "p90", "max"}
ROLLUP_DISTRIBUTIONS = ["fanOut", "fanOutImplicitMember", "fanOutChained", "wmc", "ce", "caWithinModule"]
ROLLUP_LOWER_DISTRIBUTIONS = {"fanOut", "wmc", "ce"}
ROLLUP_COUNTS = ["mutableGlobalUsers", "mutableStaticUsers", "singletonUsers", "lcom4AboveOne",
                 "typeEdges", "typeCycles", "typesInCycles", "unresolvedExtensions"]
ROLLUP_LOWER_COUNTS = {"mutableGlobalUsers", "mutableStaticUsers", "singletonUsers", "lcom4AboveOne",
                       "typeCycles", "typesInCycles"}
LCOM4_NULL_REASONS = ["not_applicable_kind", "no_stored_properties", "fewer_than_two_members", "no_state_use"]
MODULE_GROUP = ["ceAll", "cePackage", "ceWithReexports", "caDirect", "caWithReexports", "caTests", "instability",
                "importPairs"]
ROLLUP_NAMES = (
    {f"coupling.{group}.{field}" for group in ROLLUP_DISTRIBUTIONS for field in DISTRIBUTION_FIELDS}
    | {f"coupling.{name}" for name in ROLLUP_COUNTS}
    | {f"coupling.lcom4Null.{reason}" for reason in LCOM4_NULL_REASONS}
    | {f"coupling.module.{name}" for name in MODULE_GROUP}
)


def rollup_direction(metric):
    """Design 8.3's direction of a `coupling.*` roll-up name."""
    parts = metric.split(".")
    if len(parts) == 3 and parts[1] in ROLLUP_LOWER_DISTRIBUTIONS and parts[2] in SIZE_FIELDS:
        return LOWER
    if len(parts) == 2 and parts[1] in ROLLUP_LOWER_COUNTS:
        return LOWER
    return NEUTRAL


def same_number(left, right):
    if left is None or right is None:
        return left is None and right is None
    if isinstance(left, bool) or isinstance(right, bool):
        return False
    return float(left) == float(right)


def metric_delta(metric, before, after, direction):
    return {"metric": metric, "before": before, "after": after, "direction": direction}


def number_text(value):
    if value is None:
        return "null"
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return repr(value)
    return str(int(float(value))) if float(value).is_integer() else repr(float(value))


def delta_forms(deltas):
    """A list of metric deltas as comparable text tuples, by metric name."""
    return sorted((str(delta.get("metric")), number_text(delta.get("before")), number_text(delta.get("after")),
                   str(delta.get("direction"))) for delta in deltas)


def shown_forms(lists):
    if not lists:
        return "none"
    return " | ".join(", ".join(f"{metric} {before} -> {after} ({direction})"
                                for metric, before, after, direction in forms) for forms in lists)


def delta_text(delta):
    return f"{delta.get('metric')} {delta.get('before')} -> {delta.get('after')} ({delta.get('direction')})"


def same_delta(theirs, mine):
    return (theirs.get("metric") == mine["metric"] and same_number(theirs.get("before"), mine["before"])
            and same_number(theirs.get("after"), mine["after"]) and theirs.get("direction") == mine["direction"])


class DiffSnapshot:
    """One snapshot's rows, as the diff mode reads them."""

    def __init__(self, database, snapshot):
        self.id = snapshot
        row = database.execute("SELECT package, commitHash, date, isDirty FROM snapshot WHERE id = ?",
                               (snapshot,)).fetchone()
        if row is None:
            fail(f"no snapshot {snapshot} in the store")
        self.package, self.commit, self.date, dirty = row
        self.is_dirty = bool(dirty)
        run = database.execute("SELECT state, reason, version, identity, options FROM collectorRun "
                               "WHERE snapshotId = ? AND name = 'swiftstats'", (snapshot,)).fetchone()
        self.run = None if run is None else dict(zip(["state", "reason", "version", "identity", "options"], run))
        report, self.report_detail = stored_report(database, snapshot)
        self.report_read = report is not None
        # Design 4 / 7.2: syntaxCoupling is present exactly when this is set (reading 93).
        self.coupling_definition = ((report or {}).get("metrics") or {}).get("couplingDefinition")
        del report
        columns = ["key", "parentKey", "file", "kind", "module", "startLine"] + [name for name, _ in STORE_COLUMNS]
        self.records = [dict(zip(columns, values)) for values in database.execute(
            f"SELECT {', '.join(quoted(name) for name in columns)} FROM function WHERE snapshotId = ? "
            "ORDER BY rowid", (snapshot,))]
        self.keys = {record["key"] for record in self.records}
        type_columns = IDENTITY_FIELDS + ["kind", "nom", "wmcCognitive", "wmcDecisions", "lcom4", "lcom4NullReason",
                                          "ceTotal", "cycle", "caWithinModule", "ceFamily", "noa",
                                          "unresolvedTypeRefs"]
        try:
            self.types = [dict(zip(type_columns, values)) for values in database.execute(
                f"SELECT {', '.join(quoted(name) for name in type_columns)} FROM syntaxType WHERE snapshotId = ? "
                "ORDER BY ordinal", (snapshot,))]
        except sqlite3.Error:
            self.types = None
        self.rollups = {}
        for scope, name, metric, collector, value in database.execute(
                "SELECT scope, name, metric, collector, value FROM rollupMetric WHERE snapshotId = ? "
                "AND metric LIKE 'coupling.%'", (snapshot,)):
            self.rollups[(scope, name, metric)] = (collector, value)

    @property
    def has_coupling(self):
        return self.coupling_definition is not None

    def describe(self):
        return (f"snapshot {self.id}: {self.package} at {(self.commit or 'no commit')[:10]}"
                f"{' (dirty)' if self.is_dirty else ''}, {self.date}; "
                f"{len(self.records)} records, {len(self.types or [])} syntax types, "
                f"couplingDefinition {self.coupling_definition!r}")


def quoted(name):
    return '"' + name + '"'


def resolve_snapshot(database, wanted):
    """A snapshot id, or a commit (prefix of 4 or more hex digits) naming
    exactly one clean snapshot, else exactly one snapshot (reading 91). A
    text that could be both is refused."""
    by_id = None
    if wanted.isdigit() and database.execute("SELECT 1 FROM snapshot WHERE id = ?", (int(wanted),)).fetchone():
        by_id = int(wanted)
    rows = []
    if len(wanted) >= 4 and all(character in "0123456789abcdefABCDEF" for character in wanted):
        rows = database.execute("SELECT id, isDirty FROM snapshot WHERE commitHash LIKE ?",
                                (wanted.lower() + "%",)).fetchall()
    if by_id is not None and rows:
        fail(f"{wanted!r} is both a snapshot id and a commit prefix; give the full commit or another id")
    if by_id is not None:
        return by_id
    clean = [identifier for identifier, dirty in rows if not dirty]
    if len(clean) == 1:
        return clean[0]
    if len(rows) == 1:
        return rows[0][0]
    fail(f"{wanted!r} names {len(rows)} snapshots ({len(clean)} clean) and no snapshot id; give a snapshot id")
    return None


def swiftstats_outcome(older, newer):
    """PRD 6.6: whether `swiftstats` compares - ran in both with the same
    build identity, version and options, by their UTF-8 bytes, a known
    identity needed unless both sides are one snapshot (reading 102).
    Returns (outcome, detail)."""
    if older.run is None or newer.run is None or older.run["state"] != "ran" or newer.run["state"] != "ran":
        return "not-collected", (f"older {None if older.run is None else older.run['state']}, "
                                 f"newer {None if newer.run is None else newer.run['state']}")
    if older.id == newer.id:
        return "compared", "one snapshot"
    differing = [part for part in ("identity", "version", "options")
                 if (older.run[part] or "").encode("utf-8") != (newer.run[part] or "").encode("utf-8")]
    if older.run["identity"] is None or newer.run["identity"] is None:
        differing.insert(0, "identity unknown")
    if differing:
        return "not-comparable", "differs: " + ", ".join(differing)
    return "compared", f"identity {older.run['identity']}"


# ---- record pairing (reading 92) ----

SIBLING_NUMBER = re.compile(r" #\d+")
FILE_PART = re.compile(r" @ .*?(?=$|:| / )")


def stripped_key(key):
    """PRD 6.6 rule 5: a nested key with sibling numbers and file parts set
    aside."""
    return SIBLING_NUMBER.sub("", FILE_PART.sub("", key))


NESTING_SEPARATORS = (" / ", " {", ":", " @ ", " #")


class Side:
    """One snapshot's records by key."""

    def __init__(self, records):
        self.records = records
        self.by_key = defaultdict(list)
        for index, record in enumerate(records):
            self.by_key[record["key"]].append(index)

    def one(self, key, file, taken):
        """The one record with `key` not yet `taken` (and in `file`, when
        several hold the key), else None."""
        indexes = [index for index in self.by_key.get(key, []) if index not in taken]
        if len(indexes) > 1 and file is not None:
            indexes = [index for index in indexes if self.records[index]["file"] == file]
        return indexes[0] if len(indexes) == 1 else None

    def under(self, key, taken):
        """Records not yet `taken` whose key is `key` or nests under it."""
        return [index for index, record in enumerate(self.records) if index not in taken
                and (record["key"] == key or (record["key"].startswith(key)
                                              and record["key"][len(key):].startswith(NESTING_SEPARATORS)))]


class Pairing:
    """Which newer record pairs with which older one (reading 92)."""

    def __init__(self, older, newer, families):
        self.old = Side(older.records)
        self.new = Side(newer.records)
        self.pairs = {}
        self.used = set()
        self.problems = []
        self.added = set()
        self.removed = set()
        for family in families:
            statuses = family.get("statuses") or []
            if "added" in statuses:
                self.added.update(family.get("records") or [])
            elif "removed" in statuses:
                self.removed.update(family.get("records") or [])
        for family in families:
            if family.get("matchedBy") is not None and "added" not in (family.get("statuses") or []):
                self.pair_family(family)
        for key, news in self.new.by_key.items():
            olds = self.old.by_key.get(key, [])
            if len(news) == 1 and len(olds) == 1 and news[0] not in self.pairs and olds[0] not in self.used \
                    and key not in self.added and key not in self.removed:
                self.link(news[0], olds[0])
        self.unpaired = [index for index in range(len(newer.records))
                         if index not in self.pairs and newer.records[index]["key"] not in self.added]

    def link(self, new_index, old_index):
        self.pairs[new_index] = old_index
        self.used.add(old_index)

    def pair_family(self, family):
        """A family the diff matched: each of its records (`records`, the
        newer keys) pairs with the older record whose key is the same with
        the old family key at its front in place of the new one (PRD 6.6
        rule 5); what that leaves pairs by rule 5's stripped form, when it
        is unique in the family on both sides."""
        old_key = family.get("oldKey") or family["key"]
        new_key = family["key"]
        rest = []
        for key in family.get("records") or []:
            new_index = self.new.one(key, family.get("newFile"), self.pairs)
            if new_index is None:
                if not any(index in self.pairs for index in self.new.by_key.get(key, [])):
                    self.problems.append(f"family {new_key!r}: its record {key!r} isn't one record of the newer "
                                         "snapshot")
                continue
            rewritten = old_key + key[len(new_key):] if key.startswith(new_key) else key
            old_index = self.old.one(rewritten, family.get("oldFile"), self.used)
            if old_index is None:
                rest.append(new_index)
            else:
                self.link(new_index, old_index)
        if not rest:
            return
        new_forms = defaultdict(list)
        for index in rest:
            new_forms[stripped_key(self.new.records[index]["key"])].append(index)
        old_forms = defaultdict(list)
        for index in self.old.under(old_key, self.used):
            key = self.old.records[index]["key"]
            old_forms[stripped_key(new_key + key[len(old_key):])].append(index)
        for form, indexes in new_forms.items():
            if len(indexes) == 1 and len(old_forms.get(form, [])) == 1:
                self.link(indexes[0], old_forms[form][0])


def function_coupling_deltas(old_record, new_record):
    """Design 8.1: the coupling deltas of one record pair, sorted by name. A
    metric is present when the row's coupling holds a value (couplingStatus
    set) and its column isn't null; one present on one side only is no
    delta (reading 94)."""
    deltas = []
    old_on = old_record["couplingStatus"] is not None
    new_on = new_record["couplingStatus"] is not None
    for name, direction in FUNCTION_DIFF_METRICS:
        before = old_record[name] if old_on else None
        after = new_record[name] if new_on else None
        if before is None or after is None or same_number(before, after):
            continue
        deltas.append(metric_delta(name, before, after, direction))
    return sorted(deltas, key=lambda delta: delta["metric"])


# ---- the per-type block (design 8.2) ----

def type_identity(row):
    return tuple(row[field] for field in IDENTITY_FIELDS)


def type_value(row, metric):
    if metric == "inCycle":
        return 0 if row["cycle"] is None else 1
    if metric == "unresolvedTypeRefs":
        try:
            names = json.loads(row["unresolvedTypeRefs"])
        except (TypeError, ValueError):
            return None
        return len(names) if isinstance(names, list) else None
    return row[metric]


def lcom4_reading(row):
    """LCOM4 as a fact spells it (reading 95): its number, or its null reason."""
    if row["lcom4"] is not None:
        return str(row["lcom4"])
    return row["lcom4NullReason"] if row["lcom4NullReason"] is not None else "null"


def type_delta(old_row, new_row):
    """Design 8.2: one matched pair's metric deltas (by name, reading 96) and
    facts (reading 95)."""
    metrics = []
    for name, direction in TYPE_DIFF_METRICS:
        before, after = type_value(old_row, name), type_value(new_row, name)
        if before is None or after is None or same_number(before, after):
            continue
        metrics.append(metric_delta(name, before, after, direction))
    metrics.sort(key=lambda delta: delta["metric"])
    facts = []
    if old_row["kind"] != new_row["kind"]:
        facts.append(f"kind: {old_row['kind']} → {new_row['kind']}")
    old_null, new_null = old_row["lcom4"] is None, new_row["lcom4"] is None
    if (old_null != new_null) or (old_null and new_null and old_row["lcom4NullReason"] != new_row["lcom4NullReason"]):
        facts.append(f"lcom4: {lcom4_reading(old_row)} → {lcom4_reading(new_row)}")
    return metrics, facts


def expected_types(older, newer):
    """Design 8.2: the per-type block, in identity order (code points). An
    added or removed entry has no metrics and no facts (reading 98)."""
    old_types = {type_identity(row): row for row in older.types or []}
    new_types = {type_identity(row): row for row in newer.types or []}
    block = []
    for identity in sorted(set(old_types) | set(new_types)):
        if identity not in old_types:
            block.append({"identity": identity_json(identity), "status": "added", "metrics": [], "facts": []})
        elif identity not in new_types:
            block.append({"identity": identity_json(identity), "status": "removed", "metrics": [], "facts": []})
        else:
            metrics, facts = type_delta(old_types[identity], new_types[identity])
            if metrics or facts:
                block.append({"identity": identity_json(identity), "status": "changed", "metrics": metrics,
                              "facts": facts})
    return block


def predates_texts(older, newer):
    return [f"the {side} snapshot predates M7b" for side, snapshot in (("older", older), ("newer", newer))
            if not snapshot.has_coupling]


# ---- the checks ----

def check_diff_inputs(verdict, diff, older, newer):
    verdict.section("the two snapshots and the diff JSON")
    verdict.info("older " + older.describe())
    verdict.info("newer " + newer.describe())
    verdict.result("diff JSON schemaVersion is 5 (design 7.4)", diff.get("schemaVersion") == 5,
                   str(diff.get("schemaVersion")))
    for name, snapshot in (("older", older), ("newer", newer)):
        side = diff.get(name) or {}
        wanted = {"package": snapshot.package, "commit": snapshot.commit, "isDirty": snapshot.is_dirty,
                  "date": snapshot.date}
        differing = [f"{field}: diff {side.get(field)!r}, store {value!r}" for field, value in wanted.items()
                     if side.get(field) != value]
        verdict.result(f"the diff's {name} side is snapshot {snapshot.id}", not differing, "; ".join(differing))
        verdict.result(f"the {name} snapshot's report blob reads", snapshot.report_read, snapshot.report_detail)
        consistent = snapshot.has_coupling or not snapshot.types
        verdict.result(f"the {name} snapshot holds syntaxType rows only if couplingDefinition is set (design 7.2)",
                       consistent, "" if consistent else f"{len(snapshot.types)} rows, couplingDefinition nil")


def check_comparability(verdict, diff, older, newer):
    """PRD 6.6 and design 8.2's reason text. Returns whether `swiftstats`
    compares."""
    verdict.section("swiftstats comparability (PRD 6.6; design 8.2)")
    outcome, detail = swiftstats_outcome(older, newer)
    entries = [entry for entry in diff.get("collectors") or [] if entry.get("name") == "swiftstats"]
    entry = entries[0] if len(entries) == 1 else {}
    verdict.result("the diff lists swiftstats once", len(entries) == 1, f"{len(entries)} entries")
    verdict.result(f"swiftstats is {outcome} ({detail})", entry.get("outcome") == outcome,
                   f"the diff says {entry.get('outcome')!r}" if entry.get("outcome") != outcome else "")
    reason = entry.get("reason") or ""
    texts = predates_texts(older, newer)
    if outcome != "compared":
        suffix = "".join("; " + text for text in texts)
        ok = reason.endswith(suffix) and (bool(texts) or "predates M7b" not in reason) \
            and reason.count("predates M7b") == len(texts)
        verdict.result("its reason gains \"; the <older|newer> snapshot predates M7b\" exactly for each side "
                       "without syntaxCoupling (design 8.2, reading 97)", ok, repr(reason))
    else:
        verdict.result("a compared swiftstats has no reason", entry.get("reason") is None, repr(entry.get("reason")))
    return outcome == "compared"


def check_function_deltas(verdict, diff, older, newer, compared):
    verdict.section("per-function coupling deltas (design 8.1)")
    pairing = Pairing(older, newer, diff.get("families") or [])
    verdict.info(f"{len(pairing.pairs)} record pairs; {len(pairing.unpaired)} newer records outside added families "
                 f"pair with no older record; families: {len(diff.get('families') or [])}")
    verdict.result("every record of a family the diff matched is one newer record (reading 92)",
                   not pairing.problems,
                   f"{len(pairing.problems)} problems" if pairing.problems else "")
    verdict.listing(pairing.problems)
    expected = defaultdict(list)
    if compared:
        for new_index, old_index in pairing.pairs.items():
            deltas = function_coupling_deltas(older.records[old_index], newer.records[new_index])
            if deltas:
                expected[newer.records[new_index]["key"]].append(deltas)
    theirs = defaultdict(list)
    misplaced, unsorted, foreign = [], [], []
    for delta in diff.get("functions") or []:
        metrics = delta.get("metrics") or []
        names = [metric.get("metric") for metric in metrics]
        if names != sorted(names, key=nfc_order):
            unsorted.append(delta.get("key"))
        foreign += [f"{delta.get('key')}: {name}" for name in names if name in FUNCTION_NOT_DIFFED]
        coupling = [metric for metric in metrics if metric.get("metric") in FUNCTION_DIFF_NAMES]
        if coupling:
            theirs[delta.get("key")].append(coupling)
            if delta.get("key") not in newer.keys:
                misplaced.append(delta.get("key"))
    verdict.result("no FunctionDelta names a record the newer snapshot lacks", not misplaced,
                   f"{len(misplaced)}" if misplaced else "")
    verdict.listing(misplaced)
    verdict.result("each FunctionDelta's metrics are sorted by name", not unsorted,
                   f"{len(unsorted)} unsorted" if unsorted else "")
    verdict.listing(unsorted)
    verdict.result("no per-function metric is a byReceiver count, the status or the names (design 8.1)",
                   not foreign, f"{len(foreign)}" if foreign else "")
    verdict.listing(foreign)
    differences = []
    unpaired_keys = {newer.records[index]["key"] for index in pairing.unpaired}
    for key in sorted(set(expected) | set(theirs), key=nfc_order):
        mine_lists = sorted(delta_forms(deltas) for deltas in expected.get(key, []))
        their_lists = sorted(delta_forms(metrics) for metrics in theirs.get(key, []))
        if mine_lists == their_lists:
            continue
        why = " (the checker pairs no older record with it)" if key in unpaired_keys and key not in expected else ""
        differences.append(f"{key}: mine {shown_forms(mine_lists)}, diff {shown_forms(their_lists)}{why}")
    count = sum(len(lists) for lists in expected.values())
    verdict.result(f"every record pair's coupling deltas equal the diff's ({count} records with deltas"
                   f"{'' if compared else '; swiftstats not compared, so none'})", not differences,
                   f"{len(differences)} differ" if differences else "")
    verdict.listing(differences)
    tally = Counter(delta["metric"] for lists in expected.values() for deltas in lists for delta in deltas)
    if tally:
        verdict.info("deltas by metric: " + ", ".join(f"{name} {tally[name]}" for name, _ in FUNCTION_DIFF_METRICS
                                                       if tally[name]))
    with_coupling = sum(1 for new_index, old_index in pairing.pairs.items()
                        if older.records[old_index]["couplingStatus"] is not None
                        and newer.records[new_index]["couplingStatus"] is not None)
    verdict.info(f"pairs with coupling on both sides: {with_coupling} of {len(pairing.pairs)}")
    return expected


def check_type_block(verdict, diff, older, newer, compared):
    verdict.section("the per-type block (design 8.2)")
    block = diff.get("types")
    verdict.result("the diff JSON has a `types` array", isinstance(block, list), type(block).__name__)
    block = block if isinstance(block, list) else []
    texts = predates_texts(older, newer)
    warnings = diff.get("warnings") or []
    type_warnings = [text for text in warnings if text.startswith("per-type coupling not compared")]
    if compared and texts:
        wanted = [f"per-type coupling not compared: {text}" for text in texts]
        named = sorted(type_warnings, key=nfc_order) == sorted(wanted, key=nfc_order)
        verdict.result("swiftstats compares and a side has no syntaxCoupling: the warning names each such side "
                       "(design 8.2, reading 97)", named, f"diff {type_warnings}, mine {wanted}")
    else:
        verdict.result("no per-type \"not compared\" warning (none is due)", not type_warnings, repr(type_warnings))
    if not compared or texts:
        verdict.result("the per-type block is empty (" + ("swiftstats isn't compared" if not compared else
                                                          "a side predates M7b") + ")", not block,
                       f"{len(block)} entries" if block else "")
        return []
    mine = expected_types(older, newer)
    shapes = []
    for entry in block:
        if not isinstance(entry, dict) or set(entry) != TYPE_DELTA_KEYS:
            shapes.append(f"entry keys {sorted(entry) if isinstance(entry, dict) else entry!r}")
            continue
        if not isinstance(entry["identity"], dict) or set(entry["identity"]) != set(IDENTITY_FIELDS):
            shapes.append(f"identity keys {entry['identity']!r}")
        for metric in entry["metrics"] if isinstance(entry["metrics"], list) else []:
            if not isinstance(metric, dict) or not set(metric) <= METRIC_DELTA_KEYS or "metric" not in metric:
                shapes.append(f"metric delta {metric!r}")
        if not isinstance(entry["facts"], list) or not all(isinstance(fact, str) for fact in entry["facts"]):
            shapes.append(f"facts {entry['facts']!r}")
    verdict.result("each entry is {identity, status, metrics, facts} with design 8.2's identity fields",
                   not shapes, f"{len(shapes)} problems" if shapes else "")
    verdict.listing(shapes)

    def identity_of(entry):
        identity = entry.get("identity") if isinstance(entry, dict) else None
        return tuple((identity or {}).get(field) for field in IDENTITY_FIELDS)

    theirs = {}
    duplicates = []
    for entry in block:
        identity = identity_of(entry)
        if identity in theirs:
            duplicates.append(identity_text(identity))
        theirs[identity] = entry
    verdict.result("no identity is listed twice", not duplicates, ", ".join(duplicates))
    mine_by = {identity_of(entry): entry for entry in mine}
    differences = []
    for identity in sorted(set(mine_by) | set(theirs), key=lambda parts: tuple(str(part) for part in parts)):
        name = identity_text(identity)
        own, their = mine_by.get(identity), theirs.get(identity)
        if their is None:
            differences.append(f"{name}: mine {own['status']} {[delta_text(d) for d in own['metrics']]} "
                               f"{own['facts']}, the diff lists nothing")
            continue
        if own is None:
            differences.append(f"{name}: the diff lists {their.get('status')} "
                               f"{[delta_text(d) for d in their.get('metrics') or []]} {their.get('facts')}, "
                               "mine nothing (unchanged)")
            continue
        problems = []
        if their.get("status") != own["status"]:
            problems.append(f"status {their.get('status')!r}, mine {own['status']!r}")
        their_metrics = their.get("metrics") or []
        if [metric.get("metric") for metric in their_metrics] != [delta["metric"] for delta in own["metrics"]] \
                or not all(same_delta(metric, delta) for metric, delta in zip(their_metrics, own["metrics"])):
            problems.append(f"metrics {[delta_text(metric) for metric in their_metrics]}, "
                            f"mine {[delta_text(delta) for delta in own['metrics']]}")
        if sorted(their.get("facts") or []) != sorted(own["facts"]):  # order-free (reading 101)
            problems.append(f"facts {their.get('facts')}, mine {own['facts']}")
        if problems:
            differences.append(f"{name}: " + "; ".join(problems))
    verdict.result(f"every type pair's status, deltas (with directions) and facts equal the diff's "
                   f"({len(mine)} entries)", not differences, f"{len(differences)} differ" if differences else "")
    verdict.listing(differences)
    order = [identity_of(entry) for entry in block]
    verdict.result("entries are in identity order (code points; design 8.2)",
                   order == sorted(order, key=lambda parts: tuple(str(part) for part in parts)),
                   "" if order == sorted(order, key=lambda parts: tuple(str(part) for part in parts))
                   else "out of order")
    statuses = Counter(entry["status"] for entry in mine)
    facts = Counter(fact.split(":")[0] for entry in mine for fact in entry["facts"])
    metrics = Counter(delta["metric"] for entry in mine for delta in entry["metrics"])
    verdict.info(f"mine: {len(older.types or [])} older and {len(newer.types or [])} newer syntax types; "
                 + ", ".join(f"{status} {statuses[status]}" for status in ("added", "removed", "changed"))
                 + "; facts " + (", ".join(f"{name} {count}" for name, count in sorted(facts.items())) or "none")
                 + "; deltas " + (", ".join(f"{name} {metrics[name]}" for name, _ in TYPE_DIFF_METRICS
                                           if metrics[name]) or "none"))
    return mine


def check_rollup_deltas(verdict, diff, older, newer, compared):
    verdict.section("coupling.* roll-up deltas (design 8.3, 8.4)")
    unknown = sorted({f"{metric} ({side})" for side, snapshot in (("older", older), ("newer", newer))
                      for (_, _, metric) in snapshot.rollups if metric not in ROLLUP_NAMES})
    verdict.result("every stored coupling.* roll-up name is one of design 8.3's (reading 99)", not unknown,
                   f"{len(unknown)} unknown" if unknown else "")
    verdict.listing(unknown)
    collectors = sorted({f"{collector} ({metric})" for snapshot in (older, newer)
                         for (_, _, metric), (collector, _) in snapshot.rollups.items() if collector != "swiftstats"})
    verdict.result("every coupling.* roll-up belongs to swiftstats (design 8.3)", not collectors,
                   ", ".join(collectors[:5]))
    for snapshot, side in ((older, "older"), (newer, "newer")):
        if not snapshot.has_coupling:
            continue
        names = {metric for (_, _, metric) in snapshot.rollups}
        missing = sorted(ROLLUP_NAMES - names)
        verdict.info(f"{side}: {len(names)} of design 8.3's {len(ROLLUP_NAMES)} coupling.* names stored at some "
                     f"scope; {len(missing)} at none (information: an empty distribution may store none)")
        verdict.listing(missing)
    theirs = {}
    for entry in diff.get("rollups") or []:
        delta = entry.get("delta") or {}
        metric = delta.get("metric") or ""
        if metric.startswith("coupling."):
            theirs[(entry.get("scope"), entry.get("name"), metric)] = entry
    mine = {}
    one_sided = []
    if compared:
        for place in set(older.rollups) | set(newer.rollups):
            before = older.rollups.get(place, (None, None))[1]
            after = newer.rollups.get(place, (None, None))[1]
            if before is None or after is None:
                one_sided.append(place)
                continue
            if not same_number(before, after):
                mine[place] = metric_delta(place[2], before, after, rollup_direction(place[2]))
    differences = []
    for place in sorted(set(mine) | (set(theirs) - set(one_sided))):
        own, their = mine.get(place), theirs.get(place)
        label = f"{place[0]} {place[1]} {place[2]}"
        if their is None:
            differences.append(f"{label}: mine {delta_text(own)}, the diff lists nothing")
        elif own is None:
            differences.append(f"{label}: the diff lists {delta_text(their.get('delta') or {})}, mine nothing")
        elif not same_delta(their.get("delta") or {}, own) or their.get("collector") != "swiftstats":
            differences.append(f"{label}: diff {delta_text(their.get('delta') or {})} "
                               f"({their.get('collector')}), mine {delta_text(own)}")
    verdict.result(f"every coupling.* roll-up delta stored on both sides equals the diff's, with design 8.3's "
                   f"direction ({len(mine)} deltas{'' if compared else '; swiftstats not compared, so none'})",
                   not differences, f"{len(differences)} differ" if differences else "")
    verdict.listing(differences)
    listed = [place for place in one_sided if place in theirs]
    bad = []
    for place in listed:
        delta = theirs[place].get("delta") or {}
        before = older.rollups.get(place, (None, None))[1]
        after = newer.rollups.get(place, (None, None))[1]
        if delta.get("direction") != rollup_direction(place[2]) \
                or not (same_number(delta.get("before"), before) or (before is None and delta.get("before") == 0)) \
                or not (same_number(delta.get("after"), after) or (after is None and delta.get("after") == 0)):
            bad.append(f"{place[0]} {place[1]} {place[2]}: diff {delta_text(delta)}, stored {before} -> {after}")
    verdict.result("the one-sided coupling.* roll-ups the diff lists carry the stored value, null or 0, and "
                   "design 8.3's direction (reading 100)", not bad, f"{len(bad)} wrong" if bad else "")
    verdict.listing(bad)
    verdict.info(f"one-sided coupling.* roll-up numbers: {len(one_sided)}, of which the diff lists {len(listed)} "
                 "(PRD 6.6's existing rule for them isn't re-derived)")
    if not compared:
        stray = sorted(f"{scope} {name} {metric}" for scope, name, metric in theirs)
        verdict.result("no coupling.* roll-up delta while swiftstats isn't compared", not stray, f"{len(stray)}")
        verdict.listing(stray)
    return mine


def write_diff_expected(path, expected_functions, types, rollups):
    expected = {
        "functions": [{"key": key, "coupling": lists} for key, lists in
                      sorted(expected_functions.items(), key=lambda item: nfc_order(item[0]))],
        "types": types,
        "rollups": [{"scope": scope, "name": name, "collector": "swiftstats", "delta": delta}
                    for (scope, name, _), delta in sorted(rollups.items())],
    }
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(expected, handle, indent=1, sort_keys=True, ensure_ascii=False)
        handle.write("\n")


def mode_diff(args):
    diff = read_json(args.diff, "diff JSON")
    if not os.path.isfile(args.store):
        fail(f"no store at {args.store}")
    try:
        database = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
    except sqlite3.Error as error:
        fail(f"the store {args.store} doesn't open: {error}")
    verdict = Verdict(args.all)
    try:
        older = DiffSnapshot(database, resolve_snapshot(database, args.older))
        newer = DiffSnapshot(database, resolve_snapshot(database, args.newer))
    except sqlite3.Error as error:
        fail(f"the store {args.store} doesn't read: {error}")
    finally:
        database.close()
    print(f"coupling-check diff: {older.package}, snapshots {older.id} -> {newer.id}, diff JSON {args.diff}")
    check_diff_inputs(verdict, diff, older, newer)
    compared = check_comparability(verdict, diff, older, newer)
    functions = check_function_deltas(verdict, diff, older, newer, compared)
    types = check_type_block(verdict, diff, older, newer, compared)
    rollups = check_rollup_deltas(verdict, diff, older, newer, compared)
    if args.write_expected:
        write_diff_expected(args.write_expected, functions, types, rollups)
    print(f"\n{'FAIL' if verdict.failed else 'PASS'}: diff")
    return 1 if verdict.failed else 0


# --------------------------------------------------------------------------
# Modes


def mode_syntax(args):
    scan = read_scan(args.scan)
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
    cross = modes.add_parser("crosscheck", help="re-derive every cross-check item and kind (design 6)")
    cross.add_argument("scan", help="the scan JSON (`scan --index --format json`)")
    cross.add_argument("--store", help="the store the scan saved into: the inputs come from its rows")
    cross.add_argument("--snapshot", type=int, help="the snapshot id (default: the package's latest)")
    cross.add_argument("--inputs", choices=["store", "json"], default="store",
                       help="with --store, where the inputs come from (default: store)")
    cross.add_argument("--write-items", help="also write the re-derived crossCheck block here, as JSON")
    cross.add_argument("--all", action="store_true", help="list every difference")
    differ = modes.add_parser("diff", help="re-derive the coupling deltas of a `swiftstats diff` (design 8)")
    differ.add_argument("store", help="the store holding both snapshots (opened read-only)")
    differ.add_argument("older", help="the older snapshot: an id, or a commit (prefix) naming one clean snapshot")
    differ.add_argument("newer", help="the newer snapshot: an id, or a commit (prefix) naming one clean snapshot")
    differ.add_argument("diff", help="the diff JSON (`swiftstats diff <older> <newer> --format json`)")
    differ.add_argument("--write-expected", help="also write the re-derived deltas here, as JSON")
    differ.add_argument("--all", action="store_true", help="list every difference")
    args = parser.parse_args()
    if args.mode == "syntax":
        sys.exit(mode_syntax(args))
    if args.mode == "rows":
        sys.exit(mode_rows(args))
    if args.mode == "edges":
        sys.exit(mode_edges(args))
    if args.mode == "crosscheck":
        sys.exit(mode_crosscheck(args))
    if args.mode == "diff":
        sys.exit(mode_diff(args))
    fail(f"unknown mode {args.mode}")


if __name__ == "__main__":
    main()
