#!/usr/bin/env python3
"""Compare SwiftStats' parsers with the checkers, case by case (design §6).

The batch differential of the property-testing work. The exporter,
`Tests/SwiftStatsCoreTests/PBT/DifferentialExportTests.swift`, draws cases
inside the checkers' accounted domain and writes each with what SwiftStats
makes of it; this script reads that export and gives every case to the
checkers' own code, imported once (no process per case), then compares:

  build-lines  `Scripts/index-check.py`'s `Accounting` over a case's
               standard error and task log, against
               `BuildOutputReader.read(stderr:log:)`. A case is dropped when
               the checker's accounting fails it, by each test its
               `report_accounting` makes: a file's classes not adding up to
               its lines, a line in one of `UNACCOUNTED_CLASSES`, a line
               holding `ms<TAB>` that is no entry (nor a spliced one), a
               line holding `warning:` left unexplained, an excerpt echo
               that doesn't repeat its diagnostic, or a timing entry in the
               task log. The rest
               are compared as `index-check.py build-lines --compare` does:
               the five counters equal, the entries as multisets of
               `entry_identity`, the diagnostics as sets of
               `diagnostic_identity`.
  segments     `Scripts/coverage-check.py`'s `build_segments` (combining a
               range's counts with `max`, as its record path does) and
               `line_stats`, against `CoverageSegmentBuilder.segments(of:)`
               and `CoverageLineIterator.lines(of:)`. A `regions` case
               compares the segments, then `line_stats` of the checker's
               own segments with SwiftStats' lines; a `segments` case
               compares `line_stats(segments_of(...))` with SwiftStats'
               lines, and is dropped when `misordered` finds it out of
               order (the export's decoder refuses such a file, and
               `line_stats` would never return on it).

The format read is the exporter's (its file header): `<folder>/<mode>/`
holds `manifest.json`, written last (a mode without one didn't finish and
is refused), and `cases.jsonl`, one case per line, each with its `id` and
the `seed` that redraws it.

The differential end to end, from the repository root, every path in a
scratch folder (absolute, outside the repository):

    SWIFTSTATS_DIFFERENTIAL_EXPORT=<scratch>/export \\
        swift test --filter DifferentialExportTests
    TMPDIR=<scratch>/tmp python3 -I -B Scripts/differential-check.py <scratch>/export
    ls Scripts/__pycache__        # must not exist

The export writes 2,000 cases per mode from fixed seeds; set
`SWIFTSTATS_PBT_SCALE=<n>` for n times as many, and
`SWIFTSTATS_DIFFERENTIAL_SEED=<base64 of 32 bytes>` for other seeds (for
example `python3 -I -B -c 'import base64, os;
print(base64.b64encode(os.urandom(32)).decode())'`). Export into a new,
empty folder each time. Run this script only as `python3 -I -B`, so
neither it nor the checkers it imports leave bytecode in `Scripts/`.

Printed per mode: cases read, dropped (with a count per reason and the
share of cases read), compared, agreements, disagreements outside the
allow-list (each with its case, its files and both sides' outputs where
they differ; the first 20, or every one with `--all`) and allow-listed
disagreements by entry. A disagreement is allow-listed only when the
entry's one rule, changed in the checker to the other side's, makes the
case agree; the entries are `ALLOW_LIST` below, each naming its decision
or defect and the side believed. Not listed: B8 (decided U10, the checker
adopted SwiftStats' reading) and B14 (settled in PR 2 and step 13); B15
belongs to the `anchors` mode, which design v2 §6 leaves unwired, so no
case here can meet it; and design §6's two by-design differences: a
function body's timing declaration that doesn't end with `@` and the
line's place is a line the checker leaves unaccounted, so such a case is
dropped, never compared (and the exporter draws none), and an interface
buffer's place (`<Module>.<Type>.<member>:<l>:<c>:`), which the checker
renders as place `buffer` and SwiftStats as a file, has the same
`diagnostic_identity` on both sides, which leaves the place kind out.
The export doesn't exercise that last claim: its places are absolute or
`@` only, so it draws no buffer place. It was checked by hand instead
(step 27c's fixes: three buffer-place diagnostics through
`BuildOutputExportTests` and the checker, no difference).

Every mode in `MODES` must be in the export unless `--mode` names the
ones to compare (a deliberately partial run). Exit status is 0 when every
mode compared compares at least `--minimum` cases (2,000 by default:
done-when 8), drops under 10% of the cases read, and shows no
disagreement outside the allow-list; 1 when one doesn't; 2 on bad input,
a missing mode folder among them.
"""

import argparse
import importlib.util
import json
import os
import sys
import traceback
from collections import Counter

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
FORMAT = 1
MODES = ("build-lines", "segments")
LISTED = 20
DEFAULT_MINIMUM = 2000
MOST_DROPPED = 0.10


def load(name, filename):
    """One checker as a module, loaded once."""
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


INDEX_CHECK = load("index_check", "index-check.py")
COVERAGE_CHECK = load("coverage_check", "coverage-check.py")


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(2)


# --------------------------------------------------------------------------
# build-lines


def drop_reasons(accounting):
    """Why the checker's accounting fails a case, or [] when it accounts
    for every line (the case can then be compared). Each reason is one of
    the tests `index-check.py`'s `report_accounting` makes, computed as it
    computes them."""
    unaccounted_classes = INDEX_CHECK.UNACCOUNTED_CLASSES
    reasons = []
    for lines in accounting.files:
        summary = lines.summary()
        if sum(summary["classes"].values()) != summary["lines"]:
            reasons.append(f"{lines.stream} classes not adding up to its lines")
        for kind in unaccounted_classes:
            if lines.classes[kind]:
                reasons.append(f"{lines.stream} {kind}")
        timing_lines = sum(1 for clean, _ in lines.lines if "ms\t" in clean)
        read = summary["functionEntries"] + summary["expressionEntries"] + summary["splicedTimingLines"]
        if timing_lines != read:
            reasons.append(f"{lines.stream} line holding ms<TAB> not an entry")
        warning_lines = sum(1 for clean, _ in lines.lines if "warning:" in clean)
        explained = sum(1 for (clean, _), kind in zip(lines.lines, lines.kinds)
                        if "warning:" in clean and kind not in unaccounted_classes)
        if warning_lines != explained:
            reasons.append(f"{lines.stream} line holding warning: unexplained")
        if lines.echo_disagreements:
            reasons.append(f"{lines.stream} echo not repeating its diagnostic")
    if accounting.stdout_entries:
        reasons.append("timing entry in the task log")
    return reasons


def build_parse(case, folder):
    """The checker's parse of a case, rendered as `--json` writes it, or
    the reasons it is dropped."""
    stderr = os.path.join(folder, case["stderr"])
    log = os.path.join(folder, case["log"])
    accounting = INDEX_CHECK.Accounting(stderr, log, None)
    reasons = drop_reasons(accounting)
    return (None, reasons) if reasons else (accounting.render(), [])


def build_differences(mine, theirs):
    """Where the checker's parse and SwiftStats' differ: (part, checker,
    swift) triples, [] when they agree."""
    differences = []
    their_counters = theirs.get("counters", {})
    for name, value in mine["counters"].items():
        other = their_counters.get(name, "absent")
        if other != value:
            differences.append((f"counter {name}", value, other))
    own = Counter(INDEX_CHECK.entry_identity(e) for e in mine["entries"])
    their_entries = Counter(INDEX_CHECK.entry_identity({"file": None, "line": None, "column": None, **e})
                            for e in theirs.get("entries", []))
    if own != their_entries:
        differences.append(("entries (multiset)", sorted((own - their_entries).elements(), key=repr),
                            sorted((their_entries - own).elements(), key=repr)))
    own_d = {INDEX_CHECK.diagnostic_identity(d) for d in mine["diagnostics"]}
    defaults = {"file": None, "macro": None, "column": None, "id": None, "group": None, "origin": None}
    their_d = {INDEX_CHECK.diagnostic_identity({**defaults, **d}) for d in theirs.get("diagnostics", [])}
    if own_d != their_d:
        differences.append(("diagnostics (set)", sorted(own_d - their_d, key=repr),
                            sorted(their_d - own_d, key=repr)))
    return differences


def swift_build_parse(case, folder):
    with open(os.path.join(folder, case["swift"]), encoding="utf-8") as handle:
        return json.load(handle)


def compare_build_case(case, folder):
    """("dropped", reasons) or ("compared", differences)."""
    mine, reasons = build_parse(case, folder)
    if reasons:
        return "dropped", reasons
    return "compared", build_differences(mine, swift_build_parse(case, folder))


def build_files(case, folder):
    return [os.path.join(folder, case[key]) for key in ("stderr", "log", "swift")]


# --------------------------------------------------------------------------
# segments


def checker_segments(regions):
    """`build_segments` over a record's regions, a range's counts combined
    by `max` (the checker's record path, and SwiftStats' rule)."""
    built = COVERAGE_CHECK.build_segments([COVERAGE_CHECK.Region(r) for r in regions], max)
    return [segment_tuple(s) for s in built]


def segment_tuple(segment):
    """A segment as (line, column, count, hasCount, isRegionEntry,
    isGapRegion), numbers as integers and flags as booleans, so a flag
    never equals a number."""
    return (int(segment[0]), int(segment[1]), int(segment[2]),
            bool(segment[3]), bool(segment[4]), bool(segment[5]))


def line_triples(stats):
    """`line_stats`' {line: (count, partlyRun)} as sorted (line, count,
    partlyRun) triples, the export's `lines` form."""
    return [(line, int(count), bool(partly)) for line, (count, partly) in sorted(stats.items())]


def swift_lines(case):
    return [(int(line), int(count), bool(partly)) for line, count, partly in case["swift"]["lines"]]


def segments_outputs(case, line_rule):
    """The checker's outputs for a segments case: (segments or None, lines
    as triples), lines by `line_rule` over the checker's segments."""
    if case["kind"] == "regions":
        segments = checker_segments(case["regions"])
        return segments, line_triples(line_rule(segments))
    raw = case["segments"]
    return None, line_triples(line_rule(COVERAGE_CHECK.segments_of(raw)))


def segments_differences(case, line_rule):
    differences = []
    segments, lines = segments_outputs(case, line_rule)
    if segments is not None:
        theirs = [segment_tuple(s) for s in case["swift"]["segments"]]
        if segments != theirs:
            differences.append(("segments", segments, theirs))
    theirs_lines = swift_lines(case)
    if lines != theirs_lines:
        mine_set, their_set = set(lines), set(theirs_lines)
        differences.append(("lines (only on one side)", sorted(mine_set - their_set), sorted(their_set - mine_set)))
    return differences


def compare_segments_case(case, _folder):
    if case["kind"] not in ("regions", "segments"):
        return "dropped", [f"unknown kind {case['kind']!r}"]
    if case["kind"] == "segments" and COVERAGE_CHECK.misordered(case["segments"]) is not None:
        return "dropped", ["segments out of order (misordered)"]
    return "compared", segments_differences(case, COVERAGE_CHECK.line_stats)


def segments_files(_case, _folder):
    return []


# --------------------------------------------------------------------------
# The allow-list: each entry changes one checker rule to the other side's
# and says whether the case then agrees. An entry explains a disagreement
# only so; a case its rule doesn't settle stays a disagreement.


def without_gap_entries(segments):
    """`line_stats` with one rule changed: a gap region's entry segment of
    count 0 doesn't make a line partly run (SwiftStats' rule); every other
    rule is the checker's own."""
    stats = COVERAGE_CHECK.line_stats(segments)
    by_line = {}
    for segment in segments:
        by_line.setdefault(segment[0], []).append(segment)
    changed = {}
    for line, (count, partly) in stats.items():
        here = by_line.get(line, [])
        partly = count > 0 and any(s[4] and s[3] and s[2] == 0 and not s[5] for s in here)
        changed[line] = (count, partly)
    return changed


def gap_entry_rule(case, _folder):
    return not segments_differences(case, without_gap_entries)


SEPARATORS = "\x1c\x1d\x1e\x1f"


def separators_left_out(case, folder):
    """B9's rule, one way only: the checker counts some of U+001C to
    U+001F as white space, and its set without them agrees. A checker that
    already leaves them out (Swift's `isWhitespace`, the pinned behaviour)
    explains nothing here, so a SwiftStats reader that starts counting
    them is a disagreement, not an allow-listed one."""
    original = INDEX_CHECK.WHITE_SPACE
    if not any(c in original for c in SEPARATORS):
        return False
    INDEX_CHECK.WHITE_SPACE = "".join(c for c in original if c not in SEPARATORS)
    try:
        status, differences = compare_build_case(case, folder)
    finally:
        INDEX_CHECK.WHITE_SPACE = original
    return status == "compared" and not differences


class Entry:
    """One allow-list entry: the rule, what it waits on or rests on, the
    side believed, and the rule changed in the checker."""

    def __init__(self, mode, name, basis, believed, rule, explains):
        self.mode = mode
        self.name = name
        self.basis = basis
        self.believed = believed
        self.rule = rule
        self.explains = explains


ALLOW_LIST = (
    Entry("build-lines", "B9",
          "pinned behaviour, design §0 B9 (no decision): a blank line's white space is Swift's "
          "Unicode.Scalar.Properties.isWhitespace, which leaves U+001C to U+001F out; the checker's "
          "WHITE_SPACE follows it, so this entry explains only a checker that drifts back to "
          "counting them, never a SwiftStats reader that leaves the rule",
          "SwiftStats",
          "the checker counts U+001C to U+001F as white space, SwiftStats doesn't",
          separators_left_out),
    Entry("segments", "gap entry on a run line",
          "section-0 candidate, not yet numbered (PR 7, step 27a), awaiting a decision: PRD §7.8 "
          "marks a run line holding a region-entry segment that didn't run as partly run; "
          "CoverageLineIterator leaves gap segments out, as llvm's isStartOfRegion does, pinned by "
          "CoverageExampleTests.gapEntryOnRunLine (withKnownIssue)",
          "SwiftStats, as step 27a recommends (option a: the PRD sentence and line_stats change), "
          "until decided",
          "a gap region's entry segment of count 0 makes a run line partly run to line_stats, "
          "not to CoverageLineIterator",
          gap_entry_rule),
)


# --------------------------------------------------------------------------
# Reading the export and reporting


MODE_RULES = {
    "build-lines": (compare_build_case, build_files),
    "segments": (compare_segments_case, segments_files),
}


def read_mode(folder, mode):
    """(manifest, cases) of one mode's export."""
    manifest_path = os.path.join(folder, "manifest.json")
    if not os.path.isfile(manifest_path):
        fail(f"{folder} has no manifest.json: the export didn't finish, so it isn't compared")
    with open(manifest_path, encoding="utf-8") as handle:
        manifest = json.load(handle)
    if manifest.get("mode") != mode or manifest.get("format") != FORMAT:
        fail(f"{manifest_path}: mode {manifest.get('mode')!r}, format {manifest.get('format')!r}; "
             f"expected {mode!r}, format {FORMAT}")
    cases = []
    with open(os.path.join(folder, manifest.get("casesFile", "cases.jsonl")), encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            if line.strip():
                try:
                    cases.append(json.loads(line))
                except json.JSONDecodeError as error:
                    fail(f"{mode} cases.jsonl line {number}: {error}")
    if len(cases) != manifest.get("cases"):
        fail(f"{mode}: {len(cases)} cases in the cases file, the manifest says {manifest.get('cases')}")
    return manifest, cases


class Tally:
    """One mode's counts and the disagreements to list."""

    def __init__(self, mode):
        self.mode = mode
        self.read = 0
        self.dropped = Counter()
        self.dropped_cases = 0
        self.compared = 0
        self.agreements = 0
        self.allowed = Counter()
        self.disagreements = []


def run_mode(folder, mode):
    manifest, cases = read_mode(folder, mode)
    compare, files = MODE_RULES[mode]
    entries = [entry for entry in ALLOW_LIST if entry.mode == mode]
    tally = Tally(mode)
    for case in cases:
        tally.read += 1
        try:
            status, details = compare(case, folder)
        except Exception:  # A case the checker (or reading it) raises on is a disagreement.
            status, details = "compared", [("raised while comparing", traceback.format_exc().strip(),
                                            "(SwiftStats wrote an output)")]
        if status == "dropped":
            tally.dropped_cases += 1
            tally.dropped.update(details)
            continue
        tally.compared += 1
        if not details:
            tally.agreements += 1
            continue
        explained = next((entry for entry in entries if safe_explains(entry, case, folder)), None)
        if explained is not None:
            tally.allowed[explained.name] += 1
        else:
            tally.disagreements.append((case, details, files(case, folder)))
    return manifest, tally


def safe_explains(entry, case, folder):
    try:
        return entry.explains(case, folder)
    except Exception:  # An entry whose rule raises explains nothing.
        return False


def show(value):
    text = json.dumps(value, ensure_ascii=True, default=repr) if not isinstance(value, str) else value
    return text if len(text) <= 2000 else text[:2000] + f"... ({len(text)} characters)"


def report(folder, manifest, tally, show_all, minimum):
    """Print one mode's counts; True when it meets done-when 8."""
    print(f"\n== {tally.mode}: {folder}")
    print(f"  generator {manifest.get('generator')}, seed {manifest.get('seed')}, scale {manifest.get('scale')}")
    share = tally.dropped_cases / tally.read if tally.read else 0.0
    print(f"  cases read                 {tally.read}")
    print(f"  dropped                    {tally.dropped_cases} ({share:.2%} of cases read)")
    for reason, count in sorted(tally.dropped.items()):
        print(f"      {reason}: {count}")
    print(f"  compared                   {tally.compared}")
    print(f"  agreements                 {tally.agreements}")
    print(f"  disagreements (not listed) {len(tally.disagreements)}")
    shown = tally.disagreements if show_all else tally.disagreements[:LISTED]
    for case, details, paths in shown:
        print(f"    case {case.get('id')} (seed {case.get('seed')})")
        for path in paths:
            print(f"      file {path}")
        for part, checker, swift in details:
            print(f"      {part}")
            print(f"        checker: {show(checker)}")
            print(f"        swift:   {show(swift)}")
    if len(shown) < len(tally.disagreements):
        print(f"    ... and {len(tally.disagreements) - len(shown)} more (--all lists them)")
    print(f"  allow-listed               {sum(tally.allowed.values())}")
    for entry in ALLOW_LIST:
        if entry.mode == tally.mode:
            print(f"      {entry.name}: {tally.allowed[entry.name]}  ({entry.rule}; "
                  f"believed: {entry.believed}; {entry.basis})")
    checks = [
        (tally.compared >= minimum, f"at least {minimum} cases compared ({tally.compared})"),
        (share < MOST_DROPPED, f"under {MOST_DROPPED:.0%} dropped ({share:.2%})"),
        (not tally.disagreements, f"0 disagreements outside the allow-list ({len(tally.disagreements)})"),
    ]
    for ok, text in checks:
        print(f"  [{'ok' if ok else 'FAIL'}] {text}")
    return all(ok for ok, _ in checks)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("export", help="the folder SWIFTSTATS_DIFFERENTIAL_EXPORT named")
    parser.add_argument("--mode", choices=MODES, action="append",
                        help="compare only this mode (repeatable; default every mode, each required)")
    parser.add_argument("--minimum", type=int, default=DEFAULT_MINIMUM,
                        help=f"cases each mode must compare (default {DEFAULT_MINIMUM})")
    parser.add_argument("--all", action="store_true", help="list every disagreement, not the first 20")
    arguments = parser.parse_args()
    if not os.path.isdir(arguments.export):
        fail(f"no folder at {arguments.export}")
    modes = arguments.mode or list(MODES)
    missing = [m for m in modes if not os.path.isdir(os.path.join(arguments.export, m))]
    if missing:
        fail(f"no {', '.join(missing)} folder in {arguments.export}: done-when 8 needs every mode "
             "(--mode compares only the modes it names)")
    passed = True
    for mode in modes:
        folder = os.path.join(arguments.export, mode)
        manifest, tally = run_mode(folder, mode)
        passed &= report(folder, manifest, tally, arguments.all, arguments.minimum)
    print("\nRESULT: " + ("PASS" if passed else "FAIL"))
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
