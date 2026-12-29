#!/usr/bin/env python3
"""Scan small compiled packages and compare what SwiftStats says of them with
answers written beforehand from the design's words.

`Scripts/coupling-plots.py` holds the cases, their answers and the packages
they are written into. This script writes each package into a folder, runs
`swiftstats scan --index` on it, and judges the scan's JSON:

  0  the scan counts   the build and the index both ran, the edges rule is
                       the one expected, no file changed, and the two sides
                       are compared
  1  warnings          each is one that an answer expects, and none is missing
  2  unclassified      no cross-check item is, outside a known limit
  3  items             the cross-check's items are the expected ones: family,
                       side, both ends and kind; cycles and module items too
  4  masks             the index's row for each named pair has the bits it
                       must have, and no other but those it may have
  5  sides             each named pair is an edge on the right sides
  6  checker           `Scripts/coupling-check.py` passes: syntax, edges,
                       crosscheck and rows
  7  types             the index has every type an answer says is compiled, and
                       none it says is left out

A pair of types that no answer names fails, whatever its bits and kind. What
these judgements don't read is left to the checker: which type a function is
in, rows and items that are there twice, and the mask that an item repeats.
Nothing looks for a type of the index that no answer names or that is there
twice, nor, on a known limit, for one that should be left out.

A known limit is a case that holds two answers. Today's wrong one passes and is
counted. The right one fails the run with "limit <name> is fixed: update the
list". Anything else fails as a new defect. Where a limit makes the checker
fail too, it says which check fails and on what name. Any other failure counts.

Run it before merging a change to one of these: Sources/SwiftStatsCore/CrossCheck/,
Index/ReferenceSite.swift, Index/TypeEdge*.swift, Index/TypeOwnership.swift or
Coupling/SyntaxTypeJoin* (all in Sources/SwiftStatsCore), the SwiftCodeMetrics
pin, or the toolchain. It isn't part of `swift test`.

End to end, from the repository root. <scratch> is absolute and outside the
repository; the two tools are built in copies there, and run in place, beside
their bundles:

    swift build -c release --product swiftstats       # in a copy of the repository
    swift build -c release                            # in a copy of Scripts/coupling-probe
    python3 -I -B Scripts/coupling-batch.py --self-check
    python3 -I -B Scripts/coupling-batch.py <scratch>/batch \\
        --swiftstats <the built swiftstats> --probe <the built coupling-probe>
    ls Scripts/__pycache__        # must not exist

Run it only as `python3 -I -B`, so that it leaves no bytecode in `Scripts/`.
The folder must be new. A package that passes is deleted; one that fails stays
in <folder>/<package> with its sources, configuration, scan, store, logs and
answers. `results.json` in the folder records the run. A scan that takes over
five minutes gets SIGTERM, so that it stops its build and cleans up.

A package is `broken` when its scan fails, takes too long or doesn't count
(judgement 0). The reason is printed, and the run goes on with the next
package. For a compile error that is the compiler's message, with its case's
number. A module that fails can hide errors in those that import it, so a
second run may show more.

`--cases` and `--without` make a partial run. The packages that hold ordinary
cases are then written with the chosen ones only. Any other package is
written whole. The module items of a package written in part aren't judged.
`--no-checker` leaves judgement 6 out, and a package names the modes that can't
take its scan. `--expect-edges` is for a build with another edges rule.

`--self-check` builds nothing. It checks the cases and their counts, and that a
scan can meet every answer. Then it spoils a scan's JSON written from a sample's
answers, one thing at a time, and expects the judgement meant for it to fail.
Every run does this first.

Exit status: 0 when no package is broken or fails a judgement, the limits
behave as listed, and in a full run every case was compared; 1 when not; 2 on
bad arguments, a missing tool or a failed self-check.
"""

import argparse
import copy
import importlib.util
import json
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import time
from collections import Counter, defaultdict
from pathlib import Path
from typing import NamedTuple

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
REPOSITORY = os.path.dirname(HERE)
DESIGN = "Docs/m7b-design-v2.md"
EDGES_RULE = "v6"
SCAN_LIMIT = 300
STOP_LIMIT = 60
JUDGEMENTS = ("the scan counts", "warnings", "unclassified", "items", "masks", "sides", "checker", "types")
CHECKER_MODES = ("syntax", "edges", "crosscheck", "rows")
CONFIGURATION = "collectors:\n" + "".join(
    f"  {name}:\n    enabled: false\n"
    for name in ("swiftlint", "swiftprojectlint", "swiftinferproperties", "swiftclonedetector", "periphery"))


def load(name, filename):
    """A script beside this one, as a module."""
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


PLOTS = load("coupling_plots", "coupling-plots.py")


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(2)


# --------------------------------------------------------------------------
# Reading a scan


class Seen(NamedTuple):
    """A type as the scan names it. `scope` is the key of the function or the
    initial value that a local type is in, empty for any other type and None
    where the scan doesn't tell. `shared` marks an end that the cross-check
    says several types share."""
    path: str
    module: str
    scope: object = ""
    group: bool = False
    file: str = ""
    shared: bool = False


class Fact(NamedTuple):
    """An index row (`what` is "row"), a SwiftCodeMetrics edge ("syntax") or a
    cross-check item ("edges" or "referrers"). `source` is a Seen, or a
    container's description. Only a row has `bits`, its mask; only an item has
    a `side` and a `kind`."""
    what: str
    source: object
    target: Seen
    bits: frozenset = frozenset()
    side: str = ""
    kind: str = ""
    file: str = ""
    line: int = 0


class Scan(NamedTuple):
    """What the judgements read of a scan's JSON: Seens, Facts, Cycles whose
    members are Seens, pairs of a module item and its kind, and texts."""
    types: list
    facts: list
    rings: list
    modules: list
    warnings: list


def scopes(report):
    """Each index type's USR, with the scope of `Seen`.

    The index's rows don't say which function a local type is in, but a local
    type's USR begins with its function's, and `index.records` gives each
    function's USR and key. So the function is the one with the longest such
    USR. A type in an initial value has no function: its USR begins with that
    of the type holding the value, and the value's name follows. Those two
    choose among the `localTo` texts that SwiftCodeMetrics' side has for types
    of that name. A type it doesn't have counts as no local type, since one in
    an extension that spells its type another way looks the same."""
    records = {record[field]: record["key"] for record in report["index"]["records"]
               for field in ("usr", "usrAccessor") if record.get(field)}
    paths = {row["usr"]: row["typePath"] for row in report["index"]["types"]}
    known = defaultdict(set)
    for row in report["syntaxCoupling"]["types"]:
        if row["kindClass"] == "nominal":
            known[row["module"], row["typePath"]].add(row["localTo"])
    found = {}
    for row in report["index"]["types"]:
        usr, path = row["usr"], row["typePath"]
        around = [usr[:length] for length in range(len(usr) - 1, 0, -1)]
        function = next((text for text in around if text in records), "")
        # A type this one is nested in is a part of its path, not its scope.
        holder = next((text for text in around if text in paths and not path.startswith(paths[text] + ".")), "")
        texts = known[row["module"], path]
        if len(function) > len(holder):
            found[usr] = records[function]
        elif not texts or (not holder and "" in texts):
            found[usr] = ""
        elif len(texts) == 1:
            found[usr] = next(iter(texts))
        else:
            size = re.match(r"\d+", usr[len(holder):])
            start = len(holder) + size.end() if size else 0
            name = usr[start:start + int(size.group())] if size else ""
            fit = [text for text in texts if holder and paths[holder] + "::" in text
                   and re.search(rf"\b{re.escape(name)}\b", text)]
            found[usr] = fit[0] if len(fit) == 1 else None
    return found


def read_scan(report):
    """A scan's JSON as a Scan."""
    scope = scopes(report)

    def place(value, local):
        return Seen(value["typePath"], value["module"], local, value.get("kindClass") == "extensionGroup",
                    value.get("typeFile") or "", "sharedBy" in value)

    def spot(value):
        return {"file": value.get("file") or "", "line": value.get("line") or 0}

    facts, rings, modules = [], [], []
    for row in report["index"]["typeEdges"]:
        source = place(row["from"], scope.get(row["from"]["usr"])) if row.get("from") else row["fromContainer"]
        target = place(row["to"], scope.get(row["to"]["usr"]))
        facts.append(Fact("row", source, target, frozenset(row["mask"]), **spot(row)))
    for row in report["syntaxCoupling"]["typeEdges"]:
        facts.append(Fact("syntax", place(row["from"], row["from"]["localTo"]),
                          place(row["to"], row["to"]["localTo"]), **spot(row)))
    for item in report["syntaxCoupling"]["crossCheck"]["items"]:
        if item["family"] in ("edges", "referrers"):
            source = item.get("fromContainer") or place(item["from"], item["from"].get("localTo", ""))
            facts.append(Fact(item["family"], source, place(item["to"], item["to"].get("localTo", "")),
                              side=item["side"], kind=item["kind"], **spot(item)))
        elif item["family"] == "cycles":
            members = tuple(place(member, member.get("localTo", "")) for member in item["members"])
            rings.append(PLOTS.Cycle(item["side"], members, item["kind"]))
        else:
            modules.append(module_item(item))
    return Scan([place(row, scope[row["usr"]]) for row in report["index"]["types"]], facts, rings, modules,
                [warning["message"] for warning in report["warnings"]])


def module_item(item):
    """One item of the module families, as a text and its kind."""
    if item["family"] == "modulePairs":
        return f"{item['side']} pair {item['fromModule']} -> {item['toModule']}", item["kind"]
    if item["family"] == "moduleValues":
        return f"value {item['value']} of {item['module']}", item["kind"]
    return f"{item['family']} {item['module']}", item["kind"]


def scan_problems(report, edges_rule):
    """Why the scan proves nothing (judgement 0), if it doesn't."""
    found = []
    runs = {run["name"]: run for run in report["collectors"]}
    for name in ("build", "index"):
        run = runs.get(name, {"state": "absent"})
        if run["state"] != "ran":
            found.append(f"the collector {name} {run['state']}: {run.get('reason', 'no reason given')}")
    if found:
        return found
    rules = [option.split(":")[1].strip() for option in runs["index"]["options"] if option.startswith("edges:")]
    if rules != [edges_rule]:
        found.append(f"the edges rule is {', '.join(rules) or 'not given'}, not {edges_rule}")
    if report["build"]["changedFiles"] != 0:
        found.append(f"{report['build']['changedFiles']} files changed during the build")
    check = (report.get("syntaxCoupling") or {}).get("crossCheck")
    if check is None:
        found.append("the report has no cross-check")
    elif check["notCompared"] is not None:
        found.append(f"the two sides weren't compared: {check['notCompared']}")
    return found


# --------------------------------------------------------------------------
# Matching what a scan says with what an answer names


def fits(wanted, seen):
    """Whether `seen`, of a scan, is what an answer calls `wanted`. Python
    compares texts by their code points, so a name in another Unicode
    spelling is another name."""
    if isinstance(wanted, PLOTS.Box) or isinstance(seen, str):
        if not (isinstance(wanted, PLOTS.Box) and isinstance(seen, str)):
            return False
        form, _, text = seen.partition(":")
        return form == wanted.form and wanted.text in text
    path = wanted.shown or wanted.path if seen.shared else wanted.path
    if (path, wanted.module, wanted.group, wanted.file) != (seen.path, seen.module, seen.group, seen.file):
        return False
    if seen.shared:
        return True
    if wanted.within == PLOTS.UNTOLD:
        return seen.scope is None
    return wanted.within in (seen.scope or "") if wanted.within else seen.scope == ""


def is_there(wanted, seen):
    """Whether a type of the index is `wanted`, or may be, for all it tells."""
    return fits(wanted, seen) or (bool(wanted.within) and fits(wanted._replace(within=PLOTS.UNTOLD), seen))


def matches(pairs, source, target):
    """The places in `pairs` that the scan's pair stands for. When the scan
    says that several types share an end, that can be more than one. Else it is
    the innermost: a function's key holds the keys of those around it."""
    fit = [number for number, (one, other) in enumerate(pairs) if fits(one, source) and fits(other, target)]
    if len(fit) < 2 or any(isinstance(seen, Seen) and seen.shared for seen in (source, target)):
        return fit

    def depth(number):
        return tuple(seen.rfind(wanted.text) if isinstance(seen, str) else seen.scope.rfind(wanted.within)
                     for wanted, seen in zip(pairs[number], (source, target)))
    return [max(fit, key=depth)]


def label(value):
    """How a report writes one end, of an answer or of a scan."""
    if isinstance(value, str):
        return f"[{value}]"
    if isinstance(value, PLOTS.Box):
        return f"[{value.form}: ...{value.text}...]"
    text = f"{value.module}.{value.path}"
    if isinstance(value, Seen):
        local = "in a function the scan doesn't tell" if value.scope is None else value.scope and f"in {value.scope}"
    else:
        local = value.within and f"in ...{value.within}..."
    marks = [local, "extension group" if value.group else "", f"of {value.file}" if value.file else "",
             "shared" if isinstance(value, Seen) and value.shared else ""]
    return text + "".join(f" {{{mark}}}" for mark in marks if mark)


def numbers(*values):
    """The case numbers in the names of some ends or texts. A container's text
    can hold a private type's USR, whose hash is taken out: four digits in it
    are no case's number."""
    texts = [value if isinstance(value, str) else getattr(value, "path", None) or value.text for value in values]
    return {int(digits) for text in texts
            for digits in re.findall(r"(?<!\d)\d{4}(?!\d)", re.sub(r"_[0-9A-F]{32}", "", text))}


# --------------------------------------------------------------------------
# Judging


class Finding(NamedTuple):
    """One thing that isn't as it should be: the judgements it fails, what it
    is about, and the two sides, each a tuple of columns."""
    judgements: tuple
    about: str
    expected: tuple
    found: tuple


class Verdict(NamedTuple):
    """What came of a case: `state` is right, limit, fixed or failed. `may`
    holds a pair (bit, whether it was set) for each bit an answer leaves open."""
    case: object
    state: str
    findings: tuple
    may: tuple = ()


class Pair:
    """All that a scan says of one pair of types."""

    def __init__(self, facts):
        self.rows = [fact for fact in facts if fact.what == "row"]
        self.items = {(fact.what, fact.side, fact.kind) for fact in facts if fact.what in ("edges", "referrers")}
        self.mask = frozenset().union(*(row.bits for row in self.rows))
        self.syntax = any(fact.what == "syntax" for fact in facts)
        self.columns = (sides_text("edge" in self.mask, self.syntax), items_text(self.items),
                        bits_text(self.mask) if self.rows else "no index row")

    @property
    def unclassified(self):
        return any(kind == "unclassified" for _, _, kind in self.items)


def sides_text(index, syntax):
    return {(True, True): "both sides", (True, False): "index only", (False, True): "SwiftCodeMetrics only",
            (False, False): "no edge"}[index, syntax]


def bits_text(bits):
    return " ".join(bit for bit in PLOTS.BITS if bit in bits) + "".join(f" {bit}?" for bit in bits - set(PLOTS.BITS))


def items_text(items):
    """The items of a pair, one text where the edge's and the referrer's are alike."""
    families = defaultdict(list)
    for family, side, kind in sorted(items):
        families[f"{side} {kind}"].append(family)
    return ", ".join(f"{'+'.join(names)} {rest}" for rest, names in families.items()) or "no item"


def judge_link(link, pair):
    """The finding on a named pair, or None."""
    items = {(item.family, item.side, item.kind) for item in link.items()}
    failed = []
    if items != pair.items:
        failed = [2, 3] if pair.unclassified else [3]
    if link.mask is None:
        mask, wrong = "no index row", bool(pair.rows)
    else:
        mask = bits_text(link.mask.must) + (f" (may: {bits_text(link.mask.may)})" if link.mask.may else "")
        wrong = not link.mask.must <= pair.mask <= link.mask.must | link.mask.may
    if wrong:
        failed.append(4)
    if (link.index_edge, link.syntax) != ("edge" in pair.mask, pair.syntax):
        failed.append(5)
    if not failed:
        return None
    return Finding(tuple(failed), f"{label(link.source)} -> {label(link.target)}",
                   (sides_text(link.index_edge, link.syntax), items_text(items), mask), pair.columns)


def judge_stray(name, pair):
    """The finding on a pair that no answer names."""
    failed = [2] if pair.unclassified else []
    failed += [3] if pair.items else []
    failed += [5] if pair.syntax or "edge" in pair.mask else [4] if pair.rows else []
    return Finding(tuple(failed), name, ("not named by the answer", "", ""), pair.columns)


def judge_warnings(wanted, found):
    left, findings = sorted(wanted, key=len, reverse=True), []
    for message in found:
        text = next((text for text in left if text in message), None)
        if text is None:
            findings.append(Finding((1,), "a warning", ("none",), (message,)))
        else:
            left.remove(text)
    return findings + [Finding((1,), "a warning", (text,), ("none",)) for text in left]


def judge_rings(wanted, found):
    """The findings on a case's cycles."""
    def same(cycle, ring):
        return (cycle.side == ring.side and len(cycle.members) == len(ring.members)
                and all(any(fits(member, seen) for seen in ring.members) for member in cycle.members)
                and all(any(fits(member, seen) for member in cycle.members) for seen in ring.members))

    def text(ring):
        return f"{ring.side} {ring.kind}", ", ".join(sorted(map(label, ring.members)))
    findings, left = [], list(wanted)
    for ring in found:
        cycle = next((cycle for cycle in left if same(cycle, ring)), None)
        if cycle is not None:
            left.remove(cycle)
        if cycle is None or cycle.kind != ring.kind:
            failed = (2, 3) if ring.kind == "unclassified" else (3,)
            findings.append(Finding(failed, "a cycle", text(cycle) if cycle else ("none", ""), text(ring)))
    return findings + [Finding((3,), "a cycle", text(cycle), ("none", "")) for cycle in left]


def judge_types(case, answer, types):
    """The findings on the types an answer names: in the index, or left out."""
    findings = []
    # An end of a `noIndexValue` link is a type the index knows by another name.
    ends = {value for link in answer.links if link.edge != "noIndexValue" for value in (link.source, link.target)
            if isinstance(value, PLOTS.End)}
    for value in sorted(ends):
        if not value.group and value.path not in case.inactive and not any(is_there(value, seen) for seen in types):
            findings.append(Finding((7,), label(value), ("in the index",), ("not there",)))
    # A limit's `inactive` can also hold a name that the index gets wrong today.
    for seen in types if case.limit is None else ():
        if seen.path in case.inactive:
            findings.append(Finding((7,), label(seen), ("left out of the index",), ("there",)))
    return findings


def judge_answer(case, answer, part):
    """(findings, open bits) of one case against one answer."""
    findings = judge_types(case, answer, part.types) + judge_warnings(answer.warnings, part.warnings)
    named, strays = [[] for _ in answer.links], defaultdict(list)
    pairs = [(link.source, link.target) for link in answer.links]
    for fact in part.facts:
        places = matches(pairs, fact.source, fact.target)
        for number in places:
            named[number].append(fact)
        if not places:
            strays[f"{label(fact.source)} -> {label(fact.target)}"].append(fact)
    may = []
    for link, facts in zip(answer.links, named):
        pair = Pair(facts)
        findings.append(judge_link(link, pair))
        may += [(bit, bit in pair.mask) for bit in sorted(link.mask.may)] if link.mask else []
    findings += [judge_stray(name, Pair(facts)) for name, facts in sorted(strays.items())]
    findings += judge_rings(answer.cycles, part.rings)
    return tuple(filter(None, findings)), tuple(may)


def judge_case(case, part):
    """The verdict on a case. `part` is the Scan of what names it, with every
    type of the index."""
    if case.limit is None:
        findings, may = judge_answer(case, case.answer, part)
        return Verdict(case, "failed" if findings else "right", findings, may)
    findings, may = judge_answer(case, case.limit.today, part)
    if not findings:
        return Verdict(case, "limit", (), may)
    is_right = not judge_answer(case, case.answer, part)[0]
    return Verdict(case, "fixed" if is_right else "failed", findings, may)


def case_lines(texts):
    """For each file of a package, the first line and the number of each case
    in it. What is above the first belongs to the one case it names, if any."""
    found = {}
    for path, text in texts.items():
        found[path] = [(place, int(line[8:12])) for place, line in enumerate(text.split("\n"), 1)
                       if re.match(r"// case \d{4} ", line)]
        above = numbers(text.partition("\n// case ")[0])
        if found[path] and len(above) == 1:
            found[path].insert(0, (1, *above))
    return found


def case_at(lines, path, line):
    """The number of the case whose text holds a line, or None."""
    return next((number for first, number in reversed(lines.get(path, ())) if first <= line), None)


def sort_by_case(package, scan, lines):
    """What the scan says, by case number, and the findings on what is in no
    case, or in two."""
    parts = {case.number: Scan(scan.types, [], [], [], []) for case in package.cases}
    findings = []

    def owner(names, judgement, about, fact=None):
        found = {number for number in names if number in parts}
        problem = "in no case" if not found else f"in cases {', '.join(map(str, sorted(found)))}"
        if len(found) == 1:
            number = next(iter(found))
            if fact is None or not fact.line or case_at(lines, fact.file, fact.line) == number:
                return number
            problem = f"written at {fact.file}:{fact.line}, which isn't in case {number}"
        findings.append(Finding((judgement,), about, ("in one case",), (problem,)))
        return None

    for fact in scan.facts:
        judgement = 3 if fact.kind else 5 if fact.what == "syntax" or "edge" in fact.bits else 4
        about = f"{fact.what} {fact.kind} {label(fact.source)} -> {label(fact.target)}"
        number = owner(numbers(fact.source, fact.target), judgement, about, fact)
        if number is not None:
            parts[number].facts.append(fact)
    for ring in scan.rings:
        number = owner(numbers(*ring.members), 3, "a cycle of " + ", ".join(map(label, ring.members)))
        if number is not None:
            parts[number].rings.append(ring)
    for message in scan.warnings:
        named = sorted(number for number in numbers(message) if number in parts)
        if named:
            parts[named[0]].warnings.append(message)
        else:
            findings.append(Finding((1,), "a warning that names no case", ("none",), (message,)))
    return parts, findings


def judge_modules(package, found):
    """The findings on a whole package's module items."""
    wanted = [(f"{pair.side} pair {pair.source} -> {pair.target}", pair.kind) for pair in package.pairs]
    wanted += [(f"value {value.value} of {value.module}", value.kind) for value in package.values]
    wanted += [(f"testModules {name}", "testScope") for name in package.tests]
    findings = []
    for about in sorted({about for about, _ in [*wanted, *found]}):
        expected, seen = (sorted(kind for name, kind in items if name == about) for items in (wanted, found))
        if expected != seen or "unclassified" in seen:
            failed = ((2,) if "unclassified" in seen else ()) + ((3,) if expected != seen else ())
            findings.append(Finding(failed, about, (" ".join(expected) or "none",), (" ".join(seen) or "none",)))
    return findings


def judge_package(package, is_whole, scan, texts):
    """(verdicts, the package's own findings): judgements 1 to 5 and 7."""
    parts, findings = sort_by_case(package, scan, case_lines(texts))
    if is_whole:
        findings += judge_modules(package, scan.modules)
    return [judge_case(case, parts[case.number]) for case in package.cases], findings


def explains(failure, block):
    """Whether a failed check of the checker is the one a limit expects: its
    title, and nothing but the limit's name in the lines under it."""
    title, *lines = block.split("\n")
    return failure.title in title and bool(lines) and all(failure.name in line for line in lines)


def judge_checker(cases, outcomes):
    """(findings, expected failures, fixed limits) of the checker's modes.
    `outcomes` maps a mode to its exit status and its output."""
    findings, notes = [], []
    limits = [case.limit for case in cases if case.limit is not None and case.limit.checker]
    for mode, (status, output) in outcomes.items():
        if status == 0:
            continue
        blocks = re.findall(r"^  \[FAIL\].*(?:\n      .*)*", output, re.MULTILINE)
        causes = [{limit.name for limit in limits for failure in limit.checker
                   if failure.mode == mode and explains(failure, block)} for block in blocks]
        # The last line tells a mode that ran to its end from one that crashed.
        if status == 1 and blocks and all(causes) and output.rstrip().endswith(f"\nFAIL: {mode}"):
            names = ", ".join(sorted(set().union(*causes)))
            notes.append(f"the checker's {mode} fails, as expected for limit {names}")
        else:
            others = "\n".join(block for block, names in zip(blocks, causes) if not names)
            text = "\n".join(others.split("\n")[:20]) or output[-2000:]
            findings.append(Finding((6,), f"coupling-check.py {mode}", ("exit 0",), (f"exit {status}: {text}",)))
    fixed = [limit for limit in limits
             if all(outcomes[mode][0] == 0 for mode in {failure.mode for failure in limit.checker})]
    return findings, notes, fixed


# --------------------------------------------------------------------------
# Running


class Outcome:
    """One package's run."""

    def __init__(self, package):
        self.package = package
        self.broken = []
        self.verdicts = []
        self.findings = []
        self.notes = []
        self.fixed_in_checker = []
        self.seconds = {}
        self.versions = {}
        self.reached = Counter()

    @property
    def passed(self):
        return not (self.broken or self.findings or self.fixed_in_checker
                    or any(verdict.state in ("failed", "fixed") for verdict in self.verdicts))


def run_scan(command, log, environment):
    """(exit status, a complaint or None) of a scan, told to stop when it takes
    too long. SIGKILL would leave its build running, and a scan started from a
    background job ignores SIGINT."""
    with open(log, "w", encoding="utf-8") as handle:
        process = subprocess.Popen(command, stdout=handle, stderr=subprocess.STDOUT, env=environment)
        try:
            return process.wait(timeout=SCAN_LIMIT), None
        except subprocess.TimeoutExpired:
            process.terminate()
        try:
            return process.wait(timeout=STOP_LIMIT), f"the scan took over {SCAN_LIMIT} s and was stopped"
        except subprocess.TimeoutExpired:
            return None, (f"the scan took over {SCAN_LIMIT} s and is still running {STOP_LIMIT} s after "
                          f"SIGTERM, as process {process.pid}")


def compile_errors(source, texts):
    """The compiler's errors, each once, with the case it is in."""
    path = os.path.join(source, ".swiftstats/index-build/swiftstats-build.stderr")
    if not os.path.isfile(path):
        return []
    lines, found = case_lines(texts), {}
    with open(path, encoding="utf-8", errors="replace") as handle:
        for text in handle:
            match = re.match(r"(/.+?):(\d+):\d+: error: ", text)
            name = match and next((name for name in texts if match.group(1).endswith("/" + name)), None)
            if name:
                number = case_at(lines, name, int(match.group(2)))
                where = "no case" if number is None else f"case {number:04d}"
                found[f"{where}: {name}{text.rstrip()[match.end(1):]}"] = None
    return list(found)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)


def run_checker(folder, source, modes, options, environment):
    outcomes = {}
    scan, store = os.path.join(folder, "scan.json"), os.path.join(folder, "scan.sqlite")
    for mode in modes:
        command = [sys.executable, "-I", "-B", os.path.join(HERE, "coupling-check.py"), mode]
        command += [source, scan, "--probe", options.probe] if mode in ("syntax", "edges") else [scan]
        done = subprocess.run(command + ["--store", store, "--all"], stdout=subprocess.PIPE, text=True,
                              stderr=subprocess.STDOUT, env=environment, errors="replace", check=False)
        write(os.path.join(folder, f"checker-{mode}.log"), done.stdout)
        outcomes[mode] = done.returncode, done.stdout
    return outcomes


def run_package(package, is_whole, options):
    """Write a package, scan it and judge it."""
    outcome = Outcome(package)
    folder = os.path.join(options.folder, package.name)
    source, report_path = os.path.join(folder, "package"), os.path.join(folder, "scan.json")
    environment = {**os.environ, "TMPDIR": os.path.join(options.folder, "tmp")}
    texts = PLOTS.files_of(package)
    for path, text in texts.items():
        write(os.path.join(source, path), text)
    write(os.path.join(folder, "scan.yml"), CONFIGURATION + package.config)
    write(os.path.join(folder, "answers.txt"), "\n\n".join(answers_text(case) for case in package.cases) + "\n")
    started, log = time.monotonic(), os.path.join(folder, "scan.log")
    status, complaint = run_scan(
        [options.swiftstats, "scan", "--index", "--no-history", "--config", os.path.join(folder, "scan.yml"),
         "--store", os.path.join(folder, "scan.sqlite"), "--format", "json", "-o", report_path, source],
        log, environment)
    outcome.seconds["scan"] = round(time.monotonic() - started, 1)
    if complaint or status != 0 or not os.path.isfile(report_path):
        with open(log, encoding="utf-8", errors="replace") as handle:
            last = "".join(handle.readlines()[-5:]).rstrip()
        outcome.broken = [f"{complaint or f'the scan ended with status {status}'}\n{last}".rstrip()]
        return outcome
    with open(report_path, encoding="utf-8") as handle:
        report = json.load(handle)
    outcome.broken = scan_problems(report, options.expect_edges)
    if outcome.broken:
        outcome.broken = compile_errors(source, texts) or outcome.broken
        return outcome
    outcome.versions = {name: report["metrics"][name] for name in ("library", "swiftSyntax")}
    outcome.versions["swift"] = next(run["version"] for run in report["collectors"] if run["name"] == "build")
    scan = read_scan(report)
    for fact in scan.facts:
        outcome.reached.update(fact.bits if fact.what == "row" else [fact.kind] if fact.kind else [])
    outcome.reached.update([ring.kind for ring in scan.rings] + [kind for _, kind in scan.modules])
    outcome.verdicts, outcome.findings = judge_package(package, is_whole, scan, texts)
    if not options.no_checker:
        started = time.monotonic()
        modes = [mode for mode in CHECKER_MODES if mode not in package.unchecked]
        findings, outcome.notes, outcome.fixed_in_checker = judge_checker(
            package.cases, run_checker(folder, source, modes, options, environment))
        outcome.findings += findings
        outcome.notes += [f"the checker's {mode} can't take this package" for mode in package.unchecked]
        outcome.seconds["checker"] = round(time.monotonic() - started, 1)
    return outcome


# --------------------------------------------------------------------------
# Reporting


def answers_text(case):
    """A case's answers in full, for the folder of a kept package."""
    texts = [f"case {case.digits}, row {case.row}: {case.note}"]
    for name, answer in [("answer", case.answer)] + ([("today", case.limit.today)] if case.limit else []):
        texts += [f"  {name}: {value}" for value in (*answer.links, *answer.cycles, *answer.warnings)]
    return "\n".join(texts)


def cited(cite):
    """One line on what a citation names, with the design's own words."""
    with open(os.path.join(REPOSITORY, DESIGN), encoding="utf-8") as handle:
        design = handle.read().split("\n")
    kind, _, number = cite.partition(":")
    if kind == "s":
        return f"SwiftCodeMetrics' Docs/Spec.md:{number}"
    if kind == "d":
        line = int(number)
    else:
        line = next((place for place, text in enumerate(design, 1)
                     if re.search(rf"\*\*(Erratum )?{re.escape(cite)}\b", text)), 0)
        if not line:
            return cite
    text = design[line - 1].strip()
    return f"{DESIGN}:{line}{f' ({cite})' if kind != 'd' else ''}  {text[:240]}{'...' if len(text) > 240 else ''}"


def print_findings(findings):
    for finding in findings:
        failed = ", ".join(f"{number} ({JUDGEMENTS[number]})" for number in finding.judgements)
        print(f"  {finding.about}\n    fails     {failed}")
        width = max(len(finding.expected), len(finding.found))
        rows = [(*columns, *[""] * (width - len(columns))) for columns in (finding.expected, finding.found)]
        sizes = [max(len(text) for text in column) for column in zip(*rows)]
        for name, columns in zip(("expected", "found   "), rows):
            text = "   ".join(value.ljust(size) for value, size in zip(columns, sizes)).rstrip()
            print(f"    {name}  " + text.replace("\n", "\n              "))


def print_case(verdict, texts, command):
    """One block, enough to understand the failure by itself."""
    case = verdict.case
    failed = sorted({number for finding in verdict.findings for number in finding.judgements})
    print(f"\nCASE {case.digits}  row {case.row}  FAILED judgement "
          + ", ".join(f"{number} ({JUDGEMENTS[number]})" for number in failed))
    print(f"  {case.note}")
    lines = case_lines(texts)
    for path, part in case.text.items():
        first = max(line for line, number in lines[path] if number == case.number)
        print(f"  {path}:{first + 1}")
        for text in part.strip("\n").split("\n"):
            print(f"    {text}".rstrip())
    if case.limit is not None:
        if verdict.state == "fixed":
            print(f"  limit {case.limit.name} is fixed: update the list. Where the scan left today's answer:")
        else:
            print(f"  limit {case.limit.name}: neither today's answer nor the right one. Changed from today's:")
    print_findings(verdict.findings)
    for number, cite in enumerate(case.cites):
        print(f"  {'rests on' if number == 0 else '        '}  {cited(cite)}")
    if case.limit is not None:
        print(f"  limit     {case.limit.issue}")
    print(f"  repeat    {command} --cases {case.number}")


def print_package(outcome, command):
    """Everything one package has to say: a line, then a block per failure."""
    package = outcome.package
    states = Counter(verdict.state for verdict in outcome.verdicts)
    state = "broken" if outcome.broken else "passed" if outcome.passed else "FAILED"
    seconds = ", ".join(f"{name} {value} s" for name, value in outcome.seconds.items())
    counts = ", ".join(f"{states[name]} {name}" for name in ("right", "limit", "fixed", "failed") if states[name])
    print(f"{state}  {package.name}: {len(package.cases)} cases{': ' if counts else ''}{counts} ({seconds})")
    for note in outcome.notes:
        print(f"  {note}")
    texts = PLOTS.files_of(package)
    again = ",".join(str(case.number) for case in package.cases)
    if outcome.broken:
        print(f"\nPACKAGE {package.name}  BROKEN, judgement 0 ({JUDGEMENTS[0]})")
        for text in outcome.broken:
            print("  " + text.replace("\n", "\n    "))
        print(f"  repeat    {command} --cases {again}\n")
        return
    for verdict in outcome.verdicts:
        if verdict.state in ("failed", "fixed"):
            print_case(verdict, texts, command)
    if outcome.findings or outcome.fixed_in_checker:
        print(f"\nPACKAGE {package.name}  FAILED")
        print_findings(outcome.findings)
        for limit in outcome.fixed_in_checker:
            print(f"  the checker passes on limit {limit.name}, which is fixed there: update the list")
        for cite in package.cites:
            print(f"  rests on  {cited(cite)}")
        print(f"  repeat    {command} --cases {again}")
    if not outcome.passed:
        print()


def is_pass(outcomes, total, is_partial):
    """Whether a run passes: no package fails, and a full run compared all of its `total` cases."""
    compared = sum(len(outcome.verdicts) for outcome in outcomes)
    return all(outcome.passed for outcome in outcomes) and (is_partial or compared == total)


def output_of(*command):
    """A command's output, or None when it fails."""
    try:
        return subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                              check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return None


def commit_of(path):
    """The commit a file's repository is at, and whether it has changes that
    aren't committed; None for each where there is no repository."""
    folder = os.path.dirname(path)
    status = output_of("git", "-C", folder, "status", "--porcelain")
    return {"commit": output_of("git", "-C", folder, "rev-parse", "HEAD"),
            "changed": None if status is None else status != ""}


def summarize(outcomes, total, options, started):
    """Print the totals, write results.json and return the exit status."""
    verdicts = [verdict for outcome in outcomes for verdict in outcome.verdicts]
    states = Counter(verdict.state for verdict in verdicts)
    chosen = sum(len(outcome.package.cases) for outcome in outcomes)
    is_partial = bool(options.cases or options.without)
    opened = Counter(pair for verdict in verdicts for pair in verdict.may)
    may = {bit: {"set": opened[bit, True], "of": opened[bit, True] + opened[bit, False]} for bit in PLOTS.OPEN_BITS}
    limits = {verdict.case.limit.name: verdict.state for verdict in verdicts if verdict.case.limit is not None}
    reached = sum((outcome.reached for outcome in outcomes), Counter())
    broken = [outcome.package.name for outcome in outcomes if outcome.broken]
    passed = is_pass(outcomes, total, is_partial)
    print(f"\ncases compared: {len(verdicts)} of {chosen}: " + ", ".join(
        f"{states[name]} {name}" for name in ("right", "limit", "fixed", "failed")))
    print("limits: " + (", ".join(f"{name} ({state})" for name, state in limits.items()) or "none"))
    print("open bits set: " + ", ".join(f"{bit} {each['set']} of {each['of']}" for bit, each in may.items()))
    for title, names in (("kinds", PLOTS.KINDS), ("bits", PLOTS.BITS)):
        print(f"{title} reached: " + ", ".join(f"{name} {reached[name]}" for name in names if reached[name]))
        print(f"{title} not reached: " + (", ".join(name for name in names if not reached[name]) or "none"))
    if broken:
        print(f"broken: {', '.join(broken)}")
    if is_partial:
        print(f"partial: {chosen} of {total} cases")
    elif len(verdicts) < total:
        print(f"{total - len(verdicts)} cases were never compared")
    if options.no_checker:
        print("the checker didn't run (--no-checker)")
    write(os.path.join(options.folder, "results.json"), json.dumps({
        "passed": passed,
        "partial": is_partial,
        "commits": started["commits"],
        "versions": next((outcome.versions for outcome in outcomes if outcome.versions), {}),
        "edgesRule": options.expect_edges,
        "checker": not options.no_checker,
        "machine": {"model": output_of("sysctl", "-n", "hw.model"), "system": platform.platform()},
        "load": {"start": started["load"], "end": os.getloadavg()},
        "seconds": round(time.monotonic() - started["clock"], 1),
        "cases": {"total": total, "chosen": chosen, "compared": len(verdicts), **states},
        "packages": [{"name": outcome.package.name, "cases": len(outcome.package.cases), "passed": outcome.passed,
                      "broken": outcome.broken, "seconds": outcome.seconds, "notes": outcome.notes,
                      "findings": [finding._asdict() for finding in outcome.findings],
                      "fixedInChecker": [limit.name for limit in outcome.fixed_in_checker]}
                     for outcome in outcomes],
        "failed": [verdict.case.number for verdict in verdicts if verdict.state in ("failed", "fixed")],
        "limits": limits,
        "openBits": may,
        "reached": dict(sorted(reached.items())),
    }, indent=2, ensure_ascii=False) + "\n")
    print(f"\nRESULT: {'PASS' if passed else 'FAIL'} ({os.path.join(options.folder, 'results.json')})")
    return 0 if passed else 1


# --------------------------------------------------------------------------
# The self-check


def link_problems(case, link, is_limit):
    """What is wrong with one link of an answer, by the model's own rules."""
    ends = (link.source, link.target)
    must, may = link.mask or (frozenset(), frozenset())
    kinds = {kind for kind in (link.edge, link.referrer) if kind is not None}
    is_box = isinstance(link.source, PLOTS.Box)
    # A test target's edges aren't compared.
    is_compared = not (isinstance(link.source, PLOTS.End) and link.source.module.endswith("Tests"))
    checks = [
        (numbers(*ends) == {case.number}, "its names don't hold the case's number alone"),
        ((link.edge is not None) == (is_compared and link.index_edge != link.syntax),
         "it has an edge's kind though the sides agree, or none though they differ"),
        # A container spelled in two ways is one referrer, whose item is under one of them.
        ((link.referrer is not None) == (is_compared and link.index_referrer != link.syntax)
         or (is_box and link.referrer is None),
         "it has a referrer's kind though the sides agree, or none though they differ"),
        (kinds <= set(PLOTS.KINDS), "it has an unknown kind"),
        (is_limit or "unclassified" not in kinds, "it expects unclassified"),
        (must | may <= set(PLOTS.BITS), "it has an unknown bit"),
        (may <= set(PLOTS.OPEN_BITS), "it leaves a bit open that only the source decides"),
        (not must & may, "a bit both must and may be set"),
        (not (is_box and (link.syntax or "edge" in must)), "a container has an edge"),
    ]
    return [f"{label(link.source)} -> {label(link.target)}: {text}" for is_right, text in checks if not is_right]


def case_problems(case):
    """What is wrong with one case, seen by itself."""
    found = [] if case.source in PLOTS.SOURCES else [f"unknown source {case.source}"]
    if not any(re.fullmatch(r"d:\d+|E\d+|#\d+", cite) for cite in case.cites):
        found.append("no design line, erratum or issue")
    found += [f"citation {cite}" for cite in case.cites if not re.fullmatch(r"[ds]:\d+|E\d+|#\d+", cite)]
    if "NNNN" in repr(case):
        found.append("NNNN is left in it")
    answers = [(case.answer, False)] + ([(case.limit.today, True)] if case.limit is not None else [])
    for answer, is_limit in answers:
        for link in answer.links:
            found += link_problems(case, link, is_limit)
        if len({(link.source, link.target) for link in answer.links}) < len(answer.links):
            found.append("an answer names one pair twice")
        for cycle in answer.cycles:
            if numbers(*cycle.members) != {case.number} or cycle.kind not in PLOTS.KINDS \
                    or (cycle.kind == "unclassified" and not is_limit):
                found.append(f"a cycle with a strange member or kind: {', '.join(map(label, cycle.members))}")
    if case.limit is not None:
        if case.limit.today == case.answer:
            found.append("today's answer is the right one")
        if not case.limit.issue or any(failure.mode not in CHECKER_MODES or case.digits not in failure.name
                                       for failure in case.limit.checker):
            found.append("the limit names no issue, or a failure of the checker that isn't its own")
    for path, text in case.text.items():
        found += [f"{path}: {name}" for name in declaration_problems(case.digits, text)]
    return found


def declaration_problems(digits, text):
    """Names with another case's number, and types, typealiases and functions
    at file scope with none."""
    found = [f"{word} has another case's number" for word in re.findall(r"[^\W\d]\w*", text)
             if set(re.findall(r"(?<!\d)\d{4}(?!\d)", word)) - {digits}]
    depth = 0
    # A name can hold a combining accent, which `\w` leaves out.
    declared = r"\b(?:struct|class|enum|protocol|actor|typealias|func)\s+(`[^`]+`|[\w\u0300-\u036f]+)"
    for match in re.finditer(rf"[{{}}]|^@?\w*\s*import .*$|{declared}", text, re.MULTILINE):
        depth += {"{": 1, "}": -1}.get(match.group(), 0)
        if depth == 0 and match.group(1) and digits not in match.group(1):
            found.append(f"{match.group(1)} is declared without the case's number")
    return found


def all_problems(packages):
    """What is wrong with the cases: each by itself, and together."""
    cases = [case for package in packages for case in package.cases]
    found = [f"case {case.digits}: {text}" for case in cases for text in case_problems(case)]
    found += [f"case {number:04d} is there {count} times"
              for number, count in Counter(case.number for case in cases).items() if count > 1]
    limits = [case for case in cases if case.limit is not None]
    names = [f"package {package.name}" for package in packages] + [f"limit {case.limit.name}" for case in limits]
    found += [f"{name} is there {count} times" for name, count in Counter(names).items() if count > 1]
    rows, shapes = {case.row for case in limits}, {case.labels for case in limits if case.labels}
    for package in packages:
        if any(case.limit is not None for case in package.cases):
            found += [f"case {case.digits} isn't a limit or its control, but is in the limits' package {package.name}"
                      for case in package.cases if case.source != "limits"]
        else:
            found += [f"case {case.digits} has a known limit's row or labels, outside the limits' package"
                      for case in package.cases if case.row in rows or case.labels in shapes]
    return found


def census(packages):
    """The counts that `COUNTS` of coupling-plots.py must hold."""
    cases = [case for package in packages for case in package.cases]
    links = [link for case in cases for link in case.answer.links]
    masks = [link.mask for link in links if link.mask is not None]
    kinds = [item.kind for link in links for item in link.items()]
    kinds += [cycle.kind for case in cases for cycle in case.answer.cycles]
    kinds += [item.kind for package in packages for item in (*package.pairs, *package.values)]
    kinds += ["testScope" for package in packages for _ in package.tests]
    return {
        "packages": len(packages),
        "cases": len(cases),
        "limits": sum(1 for case in cases if case.limit is not None),
        "sources": dict(Counter(case.source for case in cases)),
        "rows": {source: len({case.row for case in cases if case.source == source})
                 for source in {case.source for case in cases}},
        "labels": dict(Counter(name for case in cases for name in case.labels)),
        "kinds": dict(Counter(kinds)),
        "must": dict(Counter(bit for each in masks for bit in each.must)),
        "may": dict(Counter(bit for each in masks for bit in each.may)),
    }


def count_problems(packages):
    found, listed = census(packages), PLOTS.COUNTS
    return [f"COUNTS[{name!r}] is {listed.get(name)!r}, the cases give {found.get(name)!r}"
            for name in sorted(found.keys() | listed.keys()) if found.get(name) != listed.get(name)]


def scan_of(package, takes_today, opens_bits):
    """The JSON of a scan that says just what the package's answers say: a
    limit's answer of today or its right one, with the open bits all set or
    none."""
    types, records, rows, edges, items, warnings = {}, {}, [], [], [], []
    lines = case_lines(PLOTS.files_of(package))
    syntax = {}

    def named(value):
        """An end as the scan's lists write it."""
        return {"module": value.module, "typePath": value.path, "typeFile": value.file,
                "kindClass": "extensionGroup" if value.group else "nominal",
                "localTo": "" if value.within == PLOTS.UNTOLD else value.within}

    def in_item(value):
        """An end as a cross-check item writes it: `sharedBy` where several types have the name."""
        shared = {"sharedBy": 2} if value.shown or value.within == PLOTS.UNTOLD else {}
        return {**named(value), "typePath": value.shown or value.path, **shared}

    def in_index(value):
        """An end as the index's list writes it. A local type's USR begins with its function's."""
        if value not in types:
            usr = f"t{len(types):05d};"
            if value.within and value.within != PLOTS.UNTOLD:
                function = f"f{len(types):05d};"
                records[function] = {"key": value.within, "usr": function}
                usr = function + usr
            types[value] = {**named(value), "usr": usr}
        return types[value]

    for case in package.cases:
        answer = case.limit.today if case.limit is not None and takes_today else case.answer
        path = next(iter(case.text))
        spot = {"file": path, "line": next(line for line, number in lines[path] if number == case.number)}
        warnings += [{"message": text} for text in answer.warnings]
        for link in answer.links:
            is_box = isinstance(link.source, PLOTS.Box)
            container = {"fromContainer": f"{link.source.form}:{link.source.text}"} if is_box else {}
            for value in (link.source, link.target):
                if isinstance(value, PLOTS.End):
                    if value.within != PLOTS.UNTOLD:
                        syntax.setdefault(value, named(value))
                    if not value.group and value.path not in case.inactive and link.edge != "noIndexValue":
                        in_index(value)
            if link.mask is not None:
                source = container or {"from": in_index(link.source)}
                bits = link.mask.must | (link.mask.may if opens_bits else frozenset())
                rows.append({**source, "to": in_index(link.target), "mask": sorted(bits), **spot})
            if link.syntax:
                edges.append({"from": named(link.source), "to": named(link.target), **spot})
            for item in link.items():
                items.append({"family": item.family, "side": item.side, "kind": item.kind, **spot,
                              **(container or {"from": in_item(link.source)}), "to": in_item(link.target)})
        items += [{"family": "cycles", "side": cycle.side, "kind": cycle.kind,
                   "members": [in_item(member) for member in cycle.members]} for cycle in answer.cycles]
    items += [{"family": "modulePairs", "side": pair.side, "kind": pair.kind, "fromModule": pair.source,
               "toModule": pair.target} for pair in package.pairs]
    items += [{"family": "moduleValues", "module": value.module, "value": value.value, "kind": value.kind}
              for value in package.values]
    items += [{"family": "testModules", "module": name, "kind": "testScope"} for name in package.tests]
    return {
        "collectors": [{"name": "build", "state": "ran"},
                       {"name": "index", "state": "ran", "options": [f"edges: {EDGES_RULE}: every referrer"]}],
        "build": {"changedFiles": 0},
        "warnings": warnings,
        "index": {"records": list(records.values()), "types": list(types.values()), "typeEdges": rows},
        "syntaxCoupling": {"types": list(syntax.values()), "typeEdges": edges,
                           "crossCheck": {"notCompared": None, "items": items}}}


def answer_problems(packages):
    """The answers that no scan can meet, or that can't be told from a limit's other one."""
    found = []
    for package in packages:
        texts = PLOTS.files_of(package)
        for takes_today in (True, False):
            for opens_bits in (True, False):
                scan = read_scan(scan_of(package, takes_today, opens_bits))
                verdicts, findings = judge_package(package, True, scan, texts)
                found += [f"package {package.name}: its own answers give: {finding}" for finding in findings]
                for verdict in verdicts:
                    wanted = "right" if verdict.case.limit is None else "limit" if takes_today else "fixed"
                    if verdict.state != wanted:
                        found.append(f"case {verdict.case.digits}: its own answer is judged {verdict.state}, "
                                     f"not {wanted}: {verdict.findings}")
    return found


def matching_problems():
    """What the functions that match a scan with an answer get wrong."""
    end, box, untold = PLOTS.End, PLOTS.Box, PLOTS.UNTOLD
    found = []
    for wanted, seen, is_fit in (
            (end("A"), Seen("A", "Core"), True),
            (end("A"), Seen("B", "Core"), False),
            (end("A"), Seen("A", "Ext"), False),
            (end("A"), Seen("A", "Core", group=True), False),
            (end("A", file="a.swift"), Seen("A", "Core", file="a.swift"), True),
            (end("A", file="a.swift"), Seen("A", "Core", file="b.swift"), False),
            (end("A", within="run()"), Seen("A", "Core", "Core::Own::func run()"), True),
            (end("A", within="run()"), Seen("A", "Core", "Core::Own::func walk()"), False),
            (end("A", within="run()"), Seen("A", "Core"), False),
            (end("A", within="run()"), Seen("A", "Core", None), False),
            (end("A", within="run()"), Seen("A", "Core", None, shared=True), True),
            (end("A"), Seen("A", "Core", "Core::Own::func run()"), False),
            (end("A"), Seen("A", "Core", None), False),
            (end("A", within=untold), Seen("A", "Core", None), True),
            (end("A", within=untold), Seen("A", "Core"), False),
            (end("\u00c9", shown="E\u0301"), Seen("E\u0301", "Core", shared=True), True),
            (end("\u00c9", shown="E\u0301"), Seen("\u00c9", "Core", shared=True), False),
            (end("\u00c9", shown="E\u0301"), Seen("E\u0301", "Core"), False),
            (box("record", "func run("), "record:Core::Own::func run()", True),
            (box("record", "func run("), "record:Core::Own::func walk()", False),
            (box("record", "func run("), "symbol:Core::Own::func run()", False),
            (box("record", "A"), Seen("A", "Core"), False),
            (end("A"), "record:A", False)):
        if fits(wanted, seen) != is_fit:
            found.append(f"{label(wanted)} {'should be' if is_fit else 'should not be'} {label(seen)}")
    outer, inner = end("A", within="run()"), end("A", within="walk()")
    pairs, target = [(outer, end("B")), (inner, end("B"))], Seen("B", "Core")
    for scope, shared, places in (("run()", False, [0]), ("run()::func walk()", False, [1]), (None, True, [0, 1]),
                                  ("func jump()", False, [])):
        seen = Seen("A", "Core", scope, shared=shared)
        if matches(pairs, seen, target) != places:
            found.append(f"{label(seen)} should be the places {places}, not {matches(pairs, seen, target)}")
    if not is_there(outer, Seen("A", "Core", None)) or is_there(end("A"), Seen("A", "Core", None)):
        found.append("a type whose function the scan doesn't tell may be a local type, and no other")
    if matches([(end("B"), outer), (end("B"), inner)], target, Seen("A", "Core", None, shared=True)) != [0, 1]:
        found.append("a shared target should be both types of its name")
    texts = [(box("record", "func run("), end("B")), (box("record", "func walk("), end("B"))]
    if matches(texts, "record:Core::func run()::func walk()", target) != [1]:
        found.append("a function in another should be the inner one")
    if numbers("a 12345 b") or numbers("a9001b", "c9002") != {9001, 9002}:
        found.append("only four digits by themselves are a case's number")
    if judge_warnings(["type A", "type A in"], ["type A in b", "type A"]):
        found.append("two warnings should fit two texts of which one holds the other")
    two = PLOTS.Cycle("index", (outer, inner), "nestingFamily")
    other = two._replace(members=(Seen("A", "Core", None, shared=True), Seen("C", "Core")))
    if not judge_rings((two,), (other,)):
        found.append("a cycle of two types of one name should not be a cycle of one of them and another type")
    hidden = "symbol:s:4Core3Own_AB1234CDEFABCDEFABCDEFABCDEFABCDLLV7run9001yyF"
    if numbers(hidden) != {9001}:
        found.append(f"{hidden} should hold the number 9001, not {numbers(hidden)}")
    for text, lines in (("struct A9001 {}\n\n// case 9001 S1\n", [(1, 9001), (3, 9001)]),
                        ("struct A9001 { let b: B9002 }\n\n// case 9001 S1\n", [(3, 9001)])):
        if case_lines({"a.swift": text}) != {"a.swift": lines}:
            found.append(f"the cases of {text!r} should be {lines}")
    return found + scope_problems()


def scope_problems():
    """What `scopes` gets wrong, on types whose scope is known."""
    own = "s:4Core3OwnV"
    run, walk, size = "Core::Own::func run()", "Core::Own::func walk()", "Core::String::var size"
    # Each type's USR, path and scope. None is where the scan doesn't tell.
    types = (
        (own, "Own", ""),
        # Two initial values, and one that SwiftCodeMetrics' side doesn't have. A name is part of another's.
        (own + "3one1AL_V", "A", "Core::Own::let one"), (own + "7oneMore1AL_V", "A", "Core::Own::let oneMore"),
        (own + "3six1AL_V", "A", None),
        # A function, and an initial value of a type in it
        (own + "3runyyF1CL_V", "C", run), (own + "3runyyF1CL_V3one1DL_V", "D", "Core::C::let one"),
        # Types nested in the local types of two functions
        (own + "3runyyF1LL_V", "L", run), (own + "3runyyF1LL_V1MV", "L.M", run),
        (own + "4walkyyF1LL_V", "L", walk), (own + "4walkyyF1LL_V1MV", "L.M", walk),
        # A function, and a property of a type outside the package that the index knows by its accessor
        (own + "4walkyyF1GL_V", "G", walk), ("s:SS4CoreE4sizeSivg1GL_V", "G", size),
        # A default value, whose text doesn't name the type around it
        (own + "2ony1EL_V", "E", "<context> case on"),
        # A type of the module, and a local one of its name in an initial value
        ("s:4Core1BV", "B", ""), (own + "3one1BL_V", "B", "Core::Own::let one"),
        # Two values of one name, and a type that SwiftCodeMetrics' side doesn't have
        (own + "3ten1HL_V", "H", None), ("s:4Core1NV", "N", ""))
    texts = [(path, scope) for _, path, scope in types if scope is not None and path != "N"]
    texts += [("A", "Core::Zed::let one"), ("H", "Core::Own::let ten"), ("H", "Core::Own::static let ten")]
    seen = scopes({
        "index": {"records": [{"key": run, "usr": own + "3runyyF"}, {"key": walk, "usr": own + "4walkyyF"},
                              {"key": size, "usr": "s:SS4CoreE4sizeSivp",
                               "usrAccessor": "s:SS4CoreE4sizeSivg"}],
                  "types": [{"usr": usr, "typePath": path, "module": "Core"} for usr, path, _ in types]},
        "syntaxCoupling": {"types": [{"module": "Core", "typePath": path, "localTo": scope, "kindClass": "nominal"}
                                     for path, scope in texts]
                           + [{"module": "Core", "typePath": "E", "localTo": "", "kindClass": "extensionGroup"}]}})
    return [f"the type {usr} should be in {scope!r}, not {seen[usr]!r}" for usr, _, scope in types
            if seen[usr] != scope]


def sample():
    """A package of two cases that uses every part of an answer. The second
    case is a known limit."""
    plain, local = PLOTS.HOME_PLAIN, PLOTS.End("Loc9001", within="func run()")
    ring = (PLOTS.End("Own9001"), PLOTS.End("Tgt9001"))

    def known(kind):
        return [PLOTS.index_only("Own9002", "Tgt9002", kind, plain)]
    package = PLOTS.ordinary("Sample", [
        PLOTS.case(9001, "rows", "S1", "a sample", "struct Own9001 {}\nstruct Tgt9001 {}", [
            PLOTS.agree("Own9001", "Tgt9001", plain, "implicit"),
            PLOTS.index_only("Tgt9001", "Own9001", "signatureExpression", plain),
            PLOTS.index_only("Own9001", local, "nestingFamily", plain),
            PLOTS.row_only(PLOTS.Box("record", "func make9001("), "Tgt9001", "ownerlessReferrer", PLOTS.BOX_PLAIN),
            PLOTS.syntax_only("Off9001", "Tgt9001", "buildConfiguration"),
            PLOTS.syntax_only("Mis9001", "Tgt9001", "noIndexValue")],
            "d:1", inactive=("Off9001",), warnings=["local type Loc9001 in"],
            cycles=[PLOTS.Cycle("index", ring, "signatureExpression")]),
        PLOTS.case(9002, "limits", "S2", "a sample's limit", "struct Own9002 {}\nstruct Tgt9002 {}",
                   known("localTypePlacement"), "d:1",
                   limit=PLOTS.Limit("S2", PLOTS.Answer(tuple(known("unclassified"))), "none",
                                     (PLOTS.CheckerFailure("edges", "each row", "Own9002"),)))])
    return package._replace(pairs=(PLOTS.ModulePair("Core", "Foundation", "syntax", "systemModule"),),
                            values=(PLOTS.ModuleValue("Core", "ceAll", "systemModule"),), tests=("CoreTests",))


class Spoilt:
    """A copy of the sample's scan, to change one thing in. `row`, `edge` and
    `item` are the one between two names, a container's name being its text."""

    def __init__(self, report):
        self.json = copy.deepcopy(report)
        self.types, self.rows = self.json["index"]["types"], self.json["index"]["typeEdges"]
        self.edges = self.json["syntaxCoupling"]["typeEdges"]
        self.items = self.json["syntaxCoupling"]["crossCheck"]["items"]

    @staticmethod
    def between(values, source, target):
        return next(value for value in values if "to" in value and value["to"]["typePath"] == target
                    and source == (value.get("fromContainer") or value["from"]["typePath"]))

    def row(self, source="Own9001", target="Tgt9001"):
        return self.between(self.rows, source, target)

    def edge(self, source="Own9001", target="Tgt9001"):
        return self.between(self.edges, source, target)

    def item(self, source="Tgt9001", target="Own9001", family="edges"):
        return self.between(self.of(family), source, target)

    def of(self, family):
        return [item for item in self.items if item["family"] == family]

    @property
    def cycle(self):
        return self.of("cycles")[0]

    @property
    def other_line(self):
        """A line of the second case."""
        return self.row("Own9002", "Tgt9002")["line"]

    @staticmethod
    def stranger(value, target="Low9001", **fields):
        """A copy of a row, an edge or an item, from a type no answer names to another."""
        ends = ({"module": "Core", "typePath": name, "usr": "x", "localTo": ""} for name in ("Low9001", target))
        return {**value, **dict(zip(("from", "to"), ends)), **fields}

    def turn_limit(self, kind):
        for family in ("edges", "referrers"):
            self.item("Own9002", "Tgt9002", family).update(kind=kind)


# The checker's output on the sample's limit.
EXPECTED_FAILURE = "\n  [FAIL] each row: 1 problems\n      Core::Own9002: cycle None\n\nFAIL: edges\n"
MAKER = "record:func make9001("
# (what is spoilt, how, the judgements that must fail, the states of the two cases or None for any)
SPOILS = (
    ("nothing", lambda scan: None, set(), ["right", "limit"]),
    # Judgement 0
    ("a failed build", lambda scan: scan.json["collectors"][0].update(state="failed"), {0}, []),
    ("an index that didn't run", lambda scan: scan.json["collectors"].pop(1), {0}, []),
    ("another edges rule", lambda scan: scan.json["collectors"][1].update(options=["edges: v0: none"]), {0}, []),
    ("a changed file", lambda scan: scan.json["build"].update(changedFiles=1), {0}, []),
    ("no cross-check", lambda scan: scan.json["syntaxCoupling"].pop("crossCheck"), {0}, []),
    ("no block of the two sides", lambda scan: scan.json.pop("syntaxCoupling"), {0}, []),
    ("sides not compared", lambda scan: scan.json["syntaxCoupling"]["crossCheck"].update(notCompared={}), {0}, []),
    # Judgement 1
    ("a warning added", lambda scan: scan.json["warnings"].append({"message": "Own9001 is odd"}), {1}, None),
    ("a warning of no case", lambda scan: scan.json["warnings"].append({"message": "odd"}), {1}, None),
    ("a warning left out", lambda scan: scan.json["warnings"].clear(), {1}, None),
    # Judgements 2 and 3
    ("an item unclassified", lambda scan: scan.item().update(kind="unclassified"), {2, 3}, None),
    ("a container's item unclassified",
     lambda scan: scan.item(MAKER, "Tgt9001", "referrers").update(kind="unclassified"), {2, 3}, None),
    ("another kind", lambda scan: scan.item().update(kind="crossModule"), {3}, None),
    ("another side", lambda scan: scan.item(family="referrers").update(side="syntax"), {3}, None),
    ("an item left out", lambda scan: scan.items.remove(scan.item()), {3}, None),
    ("an item in another case's lines", lambda scan: scan.item().update(line=scan.other_line), {3}, None),
    ("an item that no answer names", lambda scan: scan.items.append(scan.stranger(scan.item())), {3}, None),
    ("an unclassified item that no answer names",
     lambda scan: scan.items.append(scan.stranger(scan.item(), kind="unclassified")), {2, 3}, None),
    ("a cycle's kind", lambda scan: scan.cycle.update(kind="nestingFamily"), {3}, None),
    ("a cycle unclassified", lambda scan: scan.cycle.update(kind="unclassified"), {2, 3}, None),
    ("a cycle's side", lambda scan: scan.cycle.update(side="syntax"), {3}, None),
    ("a cycle left out", lambda scan: scan.items.remove(scan.cycle), {3}, None),
    ("a cycle's member left out", lambda scan: scan.cycle["members"].pop(), {3}, None),
    ("a cycle's member twice", lambda scan: scan.cycle["members"].append(scan.cycle["members"][0]), {3}, None),
    ("another member in a cycle", lambda scan: scan.cycle["members"][0].update(typePath="Low9001"), {3}, None),
    ("one member in place of the other",
     lambda scan: scan.cycle.update(members=[scan.cycle["members"][0]] * 2), {3}, None),
    ("a cycle of two cases", lambda scan: scan.items.append({**scan.cycle, "members": [
        scan.item()["from"], scan.item("Own9002", "Tgt9002")["from"]]}), {3}, ["right", "limit"]),
    # Judgements 4 and 5
    ("a bit left out", lambda scan: scan.row()["mask"].remove("sitePlain"), {4}, None),
    ("a bit added", lambda scan: scan.row()["mask"].append("siteQualifier"), {4}, None),
    ("a second row with another bit",
     lambda scan: scan.rows.append({**scan.row(), "mask": ["edge", "siteQualifier"]}), {4}, None),
    ("an open bit not set", lambda scan: scan.row()["mask"].remove("implicit"), set(), ["right", "limit"]),
    ("a container's bit", lambda scan: scan.row(MAKER)["mask"].append("nested"), {4}, None),
    ("another container", lambda scan: scan.row(MAKER).update(fromContainer="record:func fake9001("), {4}, None),
    ("a row left out", lambda scan: scan.rows.remove(scan.row()), {4, 5}, None),
    ("a row where none should be", lambda scan: scan.rows.append(
        {**scan.row(), "from": {**scan.row()["from"], "typePath": "Mis9001"}}), {4, 5}, None),
    ("a row in another case's lines", lambda scan: scan.row().update(line=scan.other_line), {4, 5}, None),
    ("an edge of SwiftCodeMetrics left out", lambda scan: scan.edges.remove(scan.edge()), {5}, None),
    ("an edge of SwiftCodeMetrics in another case's lines",
     lambda scan: scan.edge().update(line=scan.other_line), {5}, None),
    ("a row that no answer names", lambda scan: scan.rows.append(scan.stranger(scan.row())), {5}, None),
    ("a nested row that no answer names",
     lambda scan: scan.rows.append(scan.stranger(scan.row(), mask=["nested"])), {4}, None),
    ("an edge of SwiftCodeMetrics that no answer names",
     lambda scan: scan.edges.append(scan.stranger(scan.edge())), {5}, None),
    ("a row between two cases",
     lambda scan: scan.rows.append(scan.stranger(scan.row(), "Low9002")), {5}, ["right", "limit"]),
    # Judgement 7
    ("a compiled type missing from the index",
     lambda scan: scan.types.remove(scan.row("Own9002", "Tgt9002")["from"]), {4, 5, 7}, ["right", "failed"]),
    ("a type in the index that the build leaves out",
     lambda scan: scan.types.append({"module": "Core", "typePath": "Off9001", "usr": "x"}), {7}, ["failed", "limit"]),
    ("the local type in another function",
     lambda scan: scan.json["index"]["records"][0].update(key="func walk()"), {4, 5, 7}, None),
    # The limit
    ("a limit come right", lambda scan: scan.turn_limit("localTypePlacement"), {3}, ["right", "fixed"]),
    ("a limit gone elsewhere", lambda scan: scan.turn_limit("crossModule"), {3}, ["right", "failed"]),
)
# (what is spoilt, the mode, its exit status and output, the judgements that must fail)
CHECKER_SPOILS = (
    ("another mode of the checker", "rows", 1, EXPECTED_FAILURE.replace("edges", "rows"), {6}),
    ("a checker given bad input", "edges", 2, EXPECTED_FAILURE, {6}),
    ("a checker that crashed", "edges", 1, EXPECTED_FAILURE.replace("FAIL: edges", "KeyError: 'usr'"), {6}),
    ("a checker that fails and lists no check", "edges", 1, "\n\nFAIL: edges\n", {6}),
    ("a failed check that lists nothing", "edges", 1,
     EXPECTED_FAILURE.replace("\n\n", "\n  [FAIL] each row: 2 and 3\n\n"), {6}),
    ("another failed check on the limit", "edges", 1, EXPECTED_FAILURE.replace("each row", "each mask"), {6}),
    ("the limit's check on its name and another", "edges", 1,
     EXPECTED_FAILURE.replace("\n\nFAIL", "\n      Core::Own9001: cycle None\n\nFAIL"), {6}),
    ("the limit's check on another name", "edges", 1, EXPECTED_FAILURE.replace("Own9002", "Own9001"), {6}),
)


def sample_outcome(package, report, checker):
    """(the package's Outcome, the judgements that fail) for a scan's JSON."""
    outcome = Outcome(package)
    outcome.broken = scan_problems(report, EDGES_RULE)
    if outcome.broken:
        return outcome, {0}
    outcome.verdicts, findings = judge_package(package, True, read_scan(report), PLOTS.files_of(package))
    more, outcome.notes, outcome.fixed_in_checker = judge_checker(package.cases, checker)
    outcome.findings = findings + more
    every = [*outcome.findings, *(finding for verdict in outcome.verdicts for finding in verdict.findings)]
    return outcome, {number for finding in every for number in finding.judgements}


def judging_problems():
    """Spoil the sample one thing at a time: what isn't seen, or is seen by
    another judgement than the one meant for it."""
    package, found = sample(), []
    report = scan_of(package, True, True)
    clean = {mode: (0, "") for mode in CHECKER_MODES}
    usual = {**clean, "edges": (1, EXPECTED_FAILURE)}

    def spoil(about, change, wanted, states, checker=None, fixed=()):
        scan = Spoilt(report)
        change(scan)
        outcome, failed = sample_outcome(package, scan.json, checker or usual)
        seen, fixed_there = ([verdict.state for verdict in outcome.verdicts],
                             [limit.name for limit in outcome.fixed_in_checker])
        if failed != wanted or fixed_there != list(fixed) or (states is not None and seen != states):
            found.append(f"spoilt by {about}: judgements {sorted(failed)} fail, not {sorted(wanted)}; states {seen}")
        if is_pass([outcome], len(package.cases), True) != (not wanted and not fixed):
            found.append(f"spoilt by {about}: the run {'passes' if outcome.passed else 'fails'}")
    for values in SPOILS:
        spoil(*values)
    for family, field in (("modulePairs", "toModule"), ("modulePairs", "fromModule"), ("modulePairs", "side"),
                          ("moduleValues", "value"), ("moduleValues", "module"), ("testModules", "module")):
        for about, change, wanted in (
                (f"another {field} of",
                 lambda scan, name=family, key=field: scan.of(name)[0].update({key: "Other"}), {3}),
                ("a lost item of", lambda scan, name=family: scan.items.remove(scan.of(name)[0]), {3}),
                ("an unclassified item of",
                 lambda scan, name=family: scan.of(name)[0].update(kind="unclassified"), {2, 3})):
            spoil(f"{about} {family}", change, wanted, None)
    for about, mode, status, output, wanted in CHECKER_SPOILS:
        spoil(about, lambda scan: None, wanted, None, {**usual, mode: (status, output)})
    spoil("a checker that passes the limit", lambda scan: None, set(), ["right", "limit"], clean, ["S2"])
    right, _ = sample_outcome(package, report, usual)
    if right.verdicts[0].may != (("implicit", True),):
        found.append(f"the sample's open bit is set, not {right.verdicts[0].may}")
    if is_pass([right], len(package.cases) + 1, False) or not is_pass([right], len(package.cases) + 1, True):
        found.append("a run that compared too few cases should pass only when it is partial")
    return found


def self_check(packages):
    """Print what is wrong; True when nothing is."""
    found = all_problems(packages) + count_problems(packages)
    # The answers of a broken case can't be judged.
    found = found or answer_problems(packages) + matching_problems() + judging_problems()
    for text in found:
        print(f"  {text}")
    state, count = "FAIL" if found else "ok", sum(len(package.cases) for package in packages)
    print(f"[{state}] self-check: {count} cases in {len(packages)} packages, {len(found)} problems")
    return not found


# --------------------------------------------------------------------------
# The command line


def is_inside_repository(folder):
    """Whether a folder that doesn't exist yet would be in the repository."""
    return any(parent.exists() and parent.samefile(REPOSITORY) for parent in Path(os.path.realpath(folder)).parents)


def check_arguments(options, packages):
    if not options.folder or not options.swiftstats:
        fail("a run needs a folder and --swiftstats")
    if not os.path.isabs(options.folder):
        fail(f"{options.folder} isn't absolute")
    if os.path.lexists(options.folder):
        fail(f"{options.folder} is there already: name a new folder")
    if is_inside_repository(options.folder):
        fail(f"{options.folder} is in the repository, whose tests read every Swift file under Tests/Fixtures")
    if not options.probe and not options.no_checker:
        fail("the checker needs --probe (or leave it out with --no-checker)")
    for name in ("swiftstats", "probe"):
        path = getattr(options, name)
        if path and not (os.path.isfile(path) and os.access(path, os.X_OK)):
            fail(f"--{name}: no program at {path}")
        setattr(options, name, path and os.path.abspath(path))
    unknown = set(options.cases or ()) - {case.number for package in packages for case in package.cases}
    if unknown:
        fail(f"no case {', '.join(map(str, sorted(unknown)))}")
    if not any(chosen_packages(packages, options)):
        fail("the choice leaves no case")


def chosen_packages(packages, options):
    """(package, whether it is whole) for each package with something to judge."""
    is_partial = bool(options.cases or options.without)
    for package in packages:
        cases = tuple(case for case in package.cases if case.source not in options.without
                      and (options.cases is None or case.number in options.cases))
        if cases and not package.is_ordinary:
            cases = package.cases
        if cases or not is_partial:
            yield package._replace(cases=cases), len(cases) == len(package.cases)


def case_numbers(text):
    return {int(part) for part in text.split(",")}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("folder", nargs="?", help="a new folder, absolute and outside the repository")
    parser.add_argument("--swiftstats", help="the built swiftstats, run in place beside its bundles")
    parser.add_argument("--probe", help="the built coupling-probe, run in place beside its bundle")
    parser.add_argument("--cases", type=case_numbers, help="only these cases, as 17,204")
    parser.add_argument("--without", choices=PLOTS.SOURCES, action="append", default=[],
                        help="leave a source of cases out (repeatable)")
    parser.add_argument("--no-checker", action="store_true", help="leave judgement 6 out")
    parser.add_argument("--expect-edges", default=EDGES_RULE, metavar="RULE",
                        help=f"the edges rule the build has (default {EDGES_RULE})")
    parser.add_argument("--self-check", action="store_true", help="check the cases and the judging; build nothing")
    options = parser.parse_args()
    packages = PLOTS.packages()
    if not options.self_check:
        check_arguments(options, packages)
    if not self_check(packages):
        return 2
    if options.self_check:
        return 0
    total = sum(len(package.cases) for package in packages)
    started = {
        "clock": time.monotonic(), "load": os.getloadavg(),
        "commits": {"script": commit_of(os.path.abspath(__file__)), "swiftstats": commit_of(options.swiftstats)},
    }
    os.makedirs(os.path.join(options.folder, "tmp"))
    command = ["python3", "-I", "-B", "Scripts/coupling-batch.py", "<new folder>", "--swiftstats", options.swiftstats]
    command += ["--no-checker"] if options.no_checker else ["--probe", options.probe]
    command += ["--expect-edges", options.expect_edges] if options.expect_edges != EDGES_RULE else []
    repeat = shlex.join(command).replace("'<new folder>'", "<new folder>")
    outcomes = []
    for package, is_whole in chosen_packages(packages, options):
        outcome = run_package(package, is_whole, options)
        print_package(outcome, repeat)
        sys.stdout.flush()
        if outcome.passed:
            shutil.rmtree(os.path.join(options.folder, package.name))
        outcomes.append(outcome)
    shutil.rmtree(os.path.join(options.folder, "tmp"), ignore_errors=True)
    return summarize(outcomes, total, options, started)


if __name__ == "__main__":
    sys.exit(main())
