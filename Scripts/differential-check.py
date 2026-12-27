#!/usr/bin/env python3
"""Compare SwiftStats' parsers with the checkers, case by case (design §6).

The batch differential of the property-testing work. The exporter,
`Tests/SwiftStatsCoreTests/PBT/DifferentialExportTests.swift`, draws cases
inside the checkers' accounted domain (but for `crosscheck`'s reports with no
`index` run, which its checker refuses) and writes each with what SwiftStats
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
  crosscheck   `Scripts/coupling-check.py`'s `CrossModel` over a case's scan
               report, read by its `facts_from_scan`, against the report's
               own `syntaxCoupling.crossCheck` (M7b design §6). A case is
               dropped when the model has `problems`, by each. The rest are
               compared by the checker's `check_cross_shape` and
               `compare_cross` (every item, field for field, `notCompared`
               and each summary), then value for value. That last step sees
               what `compare_cross` lets pass: a null and an absent field,
               an absent `typeFile` and an empty one, a number and a flag
               (a whole number written `1` or `1.0` is one number),
               and the list of kinds M7b doesn't produce. It leaves out what
               the checker has no list for: which names
               `noIndexCounterpart` holds, beyond `check_cross_shape`'s
               distinct names led by `fanOut`. Nor does it judge how the
               checker reads a rule, which the product shares.

The format read is the exporter's (its file header): `<folder>/<mode>/`
holds `manifest.json`, written last (a mode without one didn't finish and
is refused), and `cases.jsonl`, one case per line, each with an `id` of its
own and the `seed` that redraws it. A file of one of the two that can't be
read as that is bad input. A case's own file that can't be read is a
disagreement of that case.

The differential end to end, from the repository root, every path in a
scratch folder (absolute, outside the repository):

    SWIFTSTATS_DIFFERENTIAL_EXPORT=<scratch>/export \\
        swift test --filter DifferentialExportTests
    TMPDIR=<scratch>/tmp python3 -I -B Scripts/differential-check.py <scratch>/export
    ls Scripts/__pycache__        # must not exist

The export writes 2,000 cases per mode (2,300 for `crosscheck`) from fixed
seeds; set `SWIFTSTATS_PBT_SCALE=<n>` for n times as many, and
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
adopted SwiftStats' reading), B14 (settled in PR 2 and step 13) and a gap's
region-entry segment on a run line (decided 2026-12-04: `line_stats`
adopted `CoverageLineIterator`'s rule, so a gap never makes a line partly
run); B15 belongs to the `anchors` mode, which design v2 §6 leaves unwired,
so no case here can meet it; and design §6's two by-design differences: a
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

`crosscheck` also checks itself, so that a comparison that skips something
can't pass. In a copy of an agreeing case it changes one thing in the block
(a value, a list's last entry left out, two entries swapped, a key left out)
and compares the copy: that must be a disagreement, and a copy without a
change must agree. It does so once for every place where a block has such a
thing. The places must include every field of the checker's `ITEM_FIELDS`
and `ENDPOINT_FIELDS`, an item of every kind M7b produces, each summary and
each reason the sides aren't compared, so an export that holds no case of
one of these doesn't pass either. The block alone doesn't show that a record's
USRs were read, so it also leaves out every record's `usr`, and then every
`usrAccessor`, in a copy of an agreeing case: some copy of each must be a
disagreement, since those USRs tell local types of one name apart (design
§3.5). And `--minimum` counts, for this mode, the agreeing cases whose two
sides are compared as well.

Every mode in `MODES` must be in the export unless `--mode` names the
ones to compare (a deliberately partial run). Exit status is 0 when every
mode compared compares at least `--minimum` cases (2,000 by default:
done-when 8), drops under 10% of the cases read, shows no disagreement
outside the allow-list and passes its checks of itself, if it has any; 1
when one doesn't; 2 on bad input, a missing mode folder, an unreadable
manifest or list of cases and a repeated `id` among them.
"""

import argparse
import copy
import importlib.util
import json
import os
import sys
import tempfile
import traceback
from collections import Counter

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
FORMAT = 1
MODES = ("build-lines", "segments", "crosscheck")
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
COUPLING_CHECK = load("coupling_check", "coupling-check.py")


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
# crosscheck


# What the checker's model says of a report it can't account for, each a
# reason to drop the case; the rest of the text names the place.
CROSS_PROBLEMS = (
    "the index collector has no run",
    "unknown mask bit",
    "no primary type record",
    "no module roll-up",
    "a typeEdge row with bit edge has no owner",
    "a syntax edge names a type the syntax types lack",
    "a syntax cycle names a type the syntax types lack",
)
# The block's one part not compared value for value: the checker holds no
# list of its own for it (its reading 75).
CROSS_NOT_COMPARED = "noIndexCounterpart"
CROSS_REASONS = ("needsIndex",) + tuple(COUPLING_CHECK.NOT_COMPARED_TEXTS)


class Failures:
    """What the checker's comparisons take for their verdict, printing
    nothing: the results that failed, each with what was listed under it."""

    def __init__(self):
        self.found = []
        self.last_failed = False

    def section(self, _title):
        self.last_failed = False

    def result(self, name, ok, detail=""):
        self.last_failed = not ok
        if not ok:
            self.found.append(f"{name}: {detail}" if detail else name)

    def info(self, _text):
        pass

    def listing(self, items):
        if self.last_failed:
            self.found += [f"    {item}" for item in items]


def cross_report(case, folder):
    with open(os.path.join(folder, case["report"]), encoding="utf-8") as handle:
        return json.load(handle)


def cross_block(report):
    return report["syntaxCoupling"]["crossCheck"]


def cross_drop_reasons(problems):
    return sorted({next((known for known in CROSS_PROBLEMS if known in problem), problem) for problem in problems})


def exact(value):
    """`value` as text that is the same only for the same JSON: a whole
    number reads the same as `1` and `1.0`, a flag is no number."""
    def plain(inner):
        if isinstance(inner, dict):
            return {key: plain(held) for key, held in inner.items()}
        if isinstance(inner, list):
            return [plain(held) for held in inner]
        return int(inner) if isinstance(inner, float) and inner.is_integer() else inner
    return json.dumps(plain(value), sort_keys=True)


def exact_differences(mine, theirs):
    """The parts of the two blocks that aren't the same value for value, a
    list by its first entry that isn't."""
    differences = []
    for name in sorted((set(mine) | set(theirs)) - {CROSS_NOT_COMPARED}):
        own, other = mine.get(name, "absent"), theirs.get(name, "absent")
        if exact(own) == exact(other):
            continue
        if not isinstance(own, list) or not isinstance(other, list):
            differences.append((name, own, other))
            continue
        place = next((number for number, pair in enumerate(zip(own, other)) if exact(pair[0]) != exact(pair[1])),
                     min(len(own), len(other)))
        differences.append((f"{name}[{place}] ({len(own)} in the checker's, {len(other)} in SwiftStats')",
                            own[place] if place < len(own) else "absent",
                            other[place] if place < len(other) else "absent"))
    return differences


def compare_crosscheck_case(case, folder):
    """("dropped", reasons) or ("compared", differences)."""
    report = cross_report(case, folder)
    model = COUPLING_CHECK.CrossModel(COUPLING_CHECK.facts_from_scan(report))
    if model.problems:
        return "dropped", cross_drop_reasons(model.problems)
    mine, theirs = model.block(), cross_block(report)
    failures = Failures()
    COUPLING_CHECK.check_cross_shape(failures, theirs)
    COUPLING_CHECK.compare_cross(failures, "the case's report", theirs, mine)
    return "compared", [(text,) for text in failures.found] + exact_differences(mine, theirs)


def crosscheck_files(case, folder):
    return [os.path.join(folder, case["report"])]


def change_value(holder, key):
    value = holder[key]
    if isinstance(value, bool):
        holder[key] = not value
    elif isinstance(value, (int, float)):
        holder[key] = value + 1
    else:
        holder[key] = (value or "") + "?"


def leave_out(holder, key):
    del holder[key]


def drop_last(holder, key):
    holder[key].pop()


def first_unequal(entries):
    """The place of the first entry unlike the one before it, or None."""
    return next((number for number in range(1, len(entries)) if entries[number - 1] != entries[number]), None)


def swap_two(holder, key):
    entries = holder[key]
    number = first_unequal(entries)
    entries[number - 1], entries[number] = entries[number], entries[number - 1]


def place_of_entry(place, entry):
    if place == "items":
        return f"items[{entry['family']}/{entry['side']}]"
    if place in ("counts", "agreements"):
        return f"{place}[{entry.get('kind') or entry.get('family')}]"
    return f"{place}[]"


def changes_at(value, path, place):
    """The changes to `value`, at `path` in a block, and to what it holds."""
    if isinstance(value, dict):
        for key, held in value.items():
            yield f"{place}.{key} left out", path + (key,), leave_out
            yield from changes_at(held, path + (key,), f"{place}.{key}")
    elif isinstance(value, list):
        if value:
            yield f"{place} without its last", path, drop_last
        if first_unequal(value) is not None:
            yield f"{place} with two swapped", path, swap_two
        for number, entry in enumerate(value):
            yield from changes_at(entry, path + (number,), place_of_entry(place, entry))
    else:
        yield f"{place} changed" + (" from null" if value is None else ""), path, change_value


def cross_changes(block):
    """Every way to change one thing in `block`: (place, path, change), the
    place a name that all things of its sort share, and the change a function
    of what holds the thing and its key there."""
    reason = (block["notCompared"] or {}).get("reason")
    for part, value in block.items():
        yield f"{part} left out", (part,), leave_out
        if part != CROSS_NOT_COMPARED:
            yield from changes_at(value, (part,), f"{part} {reason}" if part == "notCompared" and reason else part)
    for number, item in enumerate(block["items"]):
        yield f"an item's kind {item['kind']}", ("items", number, "kind"), change_value


def changed_report(report, path, change):
    """A copy of `report` with `change` made at `path` in its block."""
    copied = copy.deepcopy(report)
    holder = cross_block(copied)
    for key in path[:-1]:
        holder = holder[key]
    change(holder, path[-1])
    return copied


def places_needed():
    """The places an export must reach: what the checker's tables of design
    §6.6 name."""
    ends = {"from", "to", "members", "overlapping"}
    ordered = {"mask", "kinds", "explainedBy", "members", "overlapping"}
    lists = ("agreements", "counts", "countsBySide", "items", "notProducedInM7b")
    needed = {f"{part} left out" for part in lists + ("excluded", "notCompared", CROSS_NOT_COMPARED)}
    needed |= {f"{part} {change}" for part in lists for change in ("without its last", "with two swapped")}
    needed |= {f"agreements[{family}].count changed" for family in COUPLING_CHECK.AGREEMENT_FAMILIES}
    needed |= {f"counts[{kind}].count changed" for kind in COUPLING_CHECK.PRODUCED_KINDS}
    needed |= {f"an item's kind {kind}" for kind in COUPLING_CHECK.PRODUCED_KINDS}
    needed |= {f"countsBySide[].{name} changed" for name in ("kind", "family", "side", "count")}
    needed |= {f"excluded.{name} changed" for name in ("selfPairs", "implicitModulePairs")}
    needed |= {f"notCompared {reason}.{name} changed" for reason in CROSS_REASONS for name in ("reason", "text")}
    for (family, side), fields in COUPLING_CHECK.ITEM_FIELDS.items():
        place = f"items[{family}/{side}]"
        needed |= {f"{place}.{field} left out" for field in fields | {"family", "kind", "side"}}
        needed |= {f"{place}.{field} with two swapped" for field in fields & ordered}
        for field in fields & ends:
            entries = {"members": "[]", "overlapping": "[][]"}.get(field, "")
            needed |= {f"{place}.{field}{entries}.{name} changed" for name in COUPLING_CHECK.ENDPOINT_FIELDS}
    return needed


# The two places a function's record holds a USR that its local types' may
# begin with, which tells apart those of one name (design §3.5).
RECORD_USRS = ("usr", "usrAccessor")


def without_usrs(report, field):
    """A copy of `report` whose function records have no `field`."""
    copied = copy.deepcopy(report)
    for record in (copied.get("index") or {}).get("records") or []:
        record[field] = None
    return copied


class CrossSelfCheck:
    """The mode's check of itself (this script's header): the places changed
    in agreeing cases, the changes and the copies without one that were
    compared wrongly, the records' USRs that a case's block hangs on, and
    what the agreeing cases hold."""

    def __init__(self, compare):
        self.compare = compare
        self.places = set()
        self.read = set()
        self.wrong = []
        self.reasons = Counter()
        self.items = Counter()

    def agreed(self, case, folder):
        """Counts what an agreeing `case` holds, and changes each place in it
        that no case before it had."""
        report = cross_report(case, folder)
        block = cross_block(report)
        self.reasons[(block["notCompared"] or {}).get("reason")] += 1
        self.items.update(f"{item['family']}/{item['side']}" for item in block["items"])
        new = {}
        for place, path, change in cross_changes(block):
            if place not in self.places:
                new.setdefault(place, (path, change))
        if new and self.is_seen(case, report):
            self.wrong.append(f"a copy of case {case.get('id')} without a change is a disagreement")
        for place, (path, change) in new.items():
            if not self.is_seen(case, changed_report(report, path, change)):
                self.wrong.append(f"not seen in case {case.get('id')}: {place}")
        self.places |= new.keys()
        self.read |= {field for field in RECORD_USRS
                      if field not in self.read and self.is_seen(case, without_usrs(report, field))}

    def is_seen(self, case, report):
        """Whether `report` is a disagreement in `case`'s place, read from a
        file as the export's are."""
        with tempfile.TemporaryDirectory() as folder:
            with open(os.path.join(folder, "changed.json"), "w", encoding="utf-8") as handle:
                json.dump(report, handle)
            status, details = compared(self.compare, {**case, "report": "changed.json"}, folder)
        return status == "compared" and bool(details)

    def report(self):
        """Print what the agreeing cases hold, and each place that fails a
        check."""
        not_compared = ", ".join(f"{reason} {self.reasons[reason]}" for reason in CROSS_REASONS)
        print(f"  agreements, by reason      both sides compared {self.reasons[None]}; not compared: {not_compared}")
        items = ", ".join(f"{name} {count}" for name, count in sorted(self.items.items()))
        print(f"  items in them              {items}")
        for text in self.wrong:
            print(f"      {text}")
        for place in self.missing():
            print(f"      in no agreeing case: {place}")
        for field in self.unread():
            print(f"      no agreeing case hangs on a record's {field}")

    def missing(self):
        return sorted(places_needed() - self.places)

    def unread(self):
        return [field for field in RECORD_USRS if field not in self.read]

    def checks(self, minimum):
        both, missing, unread = self.reasons[None], self.missing(), self.unread()
        return [
            (both >= minimum, f"at least {minimum} agreeing cases with both sides compared ({both})"),
            (not self.wrong, f"a change at each of {len(self.places)} places of a block is seen, and a copy "
                             f"without one agrees ({len(self.wrong)} wrong)"),
            (not missing, f"every place needed is in some agreeing case ({len(missing)} missing)"),
            (not unread, f"leaving out the records' {' or '.join(RECORD_USRS)} is seen in some agreeing case "
                         f"({len(unread)} not)"),
        ]


# --------------------------------------------------------------------------
# The allow-list: each entry changes one checker rule to the other side's
# and says whether the case then agrees. An entry explains a disagreement
# only so; a case its rule doesn't settle stays a disagreement.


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
)


# --------------------------------------------------------------------------
# Reading the export and reporting


# What a case must have, each a text, for its files to be found and named.
CASE_KEYS = {
    "build-lines": ("id", "stderr", "log", "swift"),
    "segments": ("id", "kind"),
    "crosscheck": ("id", "report"),
}

MODE_RULES = {
    "build-lines": (compare_build_case, build_files, None),
    "segments": (compare_segments_case, segments_files, None),
    "crosscheck": (compare_crosscheck_case, crosscheck_files, CrossSelfCheck),
}


def read_json(path):
    """The one JSON object in the file at `path`."""
    try:
        with open(path, encoding="utf-8") as handle:
            value = json.load(handle)
    except (OSError, ValueError) as error:
        fail(f"{path}: {error}")
    if not isinstance(value, dict):
        fail(f"{path}: not a JSON object")
    return value


def read_cases(path, mode):
    """The cases in the file at `path`, each with the keys `mode` reads."""
    try:
        with open(path, encoding="utf-8") as handle:
            lines = list(handle)
    except (OSError, ValueError) as error:
        fail(f"{path}: {error}")
    cases, seen = [], set()
    for number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            case = json.loads(line)
        except ValueError as error:
            fail(f"{path} line {number}: {error}")
        if not isinstance(case, dict):
            fail(f"{path} line {number}: not a JSON object")
        absent = [key for key in CASE_KEYS[mode] if not isinstance(case.get(key), str)]
        if absent:
            fail(f"{path} line {number}: no text at {', '.join(absent)}")
        if case["id"] in seen:
            fail(f"{path} line {number}: a second case {case['id']}")
        seen.add(case["id"])
        cases.append(case)
    return cases


def read_mode(folder, mode):
    """(manifest, cases) of one mode's export."""
    manifest_path = os.path.join(folder, "manifest.json")
    if not os.path.isfile(manifest_path):
        fail(f"{folder} has no manifest.json: the export didn't finish, so it isn't compared")
    manifest = read_json(manifest_path)
    if manifest.get("mode") != mode or manifest.get("format") != FORMAT:
        fail(f"{manifest_path}: mode {manifest.get('mode')!r}, format {manifest.get('format')!r}; "
             f"expected {mode!r}, format {FORMAT}")
    cases = read_cases(os.path.join(folder, str(manifest.get("casesFile", "cases.jsonl"))), mode)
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
        self.self_check = None


def compared(compare, case, folder):
    """`compare`'s answer for a case; one the checker (or reading it) raises
    on is a disagreement."""
    try:
        return compare(case, folder)
    except Exception:
        return "compared", [("raised while comparing", traceback.format_exc().strip(), "(SwiftStats wrote an output)")]


def run_mode(folder, mode):
    manifest, cases = read_mode(folder, mode)
    compare, files, self_check = MODE_RULES[mode]
    entries = [entry for entry in ALLOW_LIST if entry.mode == mode]
    tally = Tally(mode)
    tally.self_check = self_check and self_check(compare)
    for case in cases:
        tally.read += 1
        status, details = compared(compare, case, folder)
        if status == "dropped":
            tally.dropped_cases += 1
            tally.dropped.update(details)
            continue
        tally.compared += 1
        if not details:
            tally.agreements += 1
            if tally.self_check is not None:
                tally.self_check.agreed(case, folder)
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
        for part, *outputs in details:
            print(f"      {part}")
            for side, output in zip(("checker: ", "swift:   "), outputs):
                print(f"        {side}{show(output)}")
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
    if tally.self_check is not None:
        tally.self_check.report()
        checks += tally.self_check.checks(minimum)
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
