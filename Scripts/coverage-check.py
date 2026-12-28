#!/usr/bin/env python3
"""Check a `swiftstats scan --coverage` result independently (M5 done-when).

The coverage collector maps llvm-cov's export onto the scan's records. This
script checks that mapping without using any of SwiftStats' code: it reads
the scan JSON, the export the collector left in the package's coverage
build directory, and what llvm-cov itself prints, and runs these checks
(PRD M5 design, section 9):

  1a  every kept file's per-line data equals `llvm-cov export -format=lcov`
      DA lines: the same lines, the same counts (saturated counts, which lcov
      prints as UInt64, read as Int64.max).
  1b  every mapped line of a kept file lies in some record's line span or in
      exactly one attachment, and the attachments' line figures are exactly
      the mapped lines outside every record's span. Records' own line
      figures are not summed: by llvm-cov's per-function rule a line shared
      by sibling one-line accessors counts for each of them. Every line a
      record counts is a mapped line of its file.
  1c  `llvm-cov report -show-functions` agrees: this script's per-function
      figures equal it for every entry of a kept file (so its line rule is
      llvm-cov's); records made of one entry equal it exactly, parents of
      nested records equal it minus the lines given to the nested records,
      and every record's regions equal its entries' rows minus the regions
      dropped as same-range duplicates.
  1d  the demangled name of every entry mapped to a record agrees with the
      record's key: its innermost context that isn't a closure or default
      argument has the record's type path, base name, argument labels and
      accessor kind; a local declaration or a local type's member also
      names what the record is nested in. A type path is compared without
      its generic arguments (`[T]` is `Swift.Array`), and one written with
      an alias or an Objective-C type's Swift name only with the other
      entries of its file. A local type's stored property
      initializer, and a local accessor with no record (a lazy variable's),
      name the record holding them. Names are read from the demangler's
      node tree (`swift demangle --tree-only`). Every exception is listed.
  1e  a reimplementation of the mapping rules (design section 2) gives
      exactly the scan JSON's `coverage`: records (but not their `link`,
      `linkedTests` and `directTests`), attachments, unmapped entries,
      dropped files, bundles, saturation, per-file lines and, from scan
      schema 12 on, each file's `markers` and `generated` and each
      attachment's `onUse` and `generated` (PRD section 7.8, "Figures" and
      "JSON"). A difference names the fields that differ, with this script's
      value and the scan's.
  1f  a record is marked `inStartedPrograms` (scan schema 14 on) exactly
      when a raw profile that no test bundle wrote, so one of a program the
      tests started or a dynamic library they loaded, says one of its
      export entries ran. A record with no entry is one no test bundle has
      code for: SwiftStats looks its USR up, and this script, which reads no
      index, asks that some function of that name and module ran in such a
      profile, and that each such function has a marked record of its name,
      so one missing mark among records that share a name isn't noticed.
      Top-level code is marked exactly when its entry ran. The functions
      that ran and that SwiftStats can't mark are listed: local ones, and
      those with a C or Objective-C name.
  2   unmapped entries are listed, and at least 95% of the code regions of
      kept files' entries that fall inside records are mapped; attached
      entries and entries of unscanned files are counted separately.

The reimplementation follows the design's words and llvm's own algorithms
(SegmentBuilder and LineCoverageIterator in CoverageMapping.cpp), not
SwiftStats' Swift code. One input is approximate: a file with top-level code
needs its top-level statement lines, which this script finds with a small
tokenizer (`statement_lines`); no other file needs them.

The crash marks (`markers`) and `onUse` need a real parse of the source:
where each `!`, closure, block and condition is. `swiftc -dump-parse` gives
expressions no positions, so the checker's own SwiftSyntax program lists them
(the `spans` mode of `Scripts/coupling-probe`, which shares no code with
SwiftStats), and every judgement on them is made here (`SourceMarks`). What
the compiler counts was read from its own coverage maps and checked against
programs that record what ran. What this script can't tell:

  - which call or getter under a `try` threw. What PRD §7.8 names is taken
    to throw: what has the name of a property the package declares with
    `get throws`, a member or a bare name that no local variable, parameter,
    capture or pattern hides, a task's awaited `value`, and an awaited
    `async let`. When a region starts after a call there, or none can
    because the call ends a `try?` or a `return`, nothing else is, so a
    getter of another package that threw goes unnoticed. A call of such a
    name is taken to call what the getter gives only when that can be a
    closure that can throw, or some other value when any type of the package
    has a throwing `callAsFunction` (an optional, a collection or a type like
    `Data` only when a protocol or another package's type has it here), and
    when neither the arguments nor a function around the call that takes them
    show that a function is called. The scan knows fewer of those functions,
    none in another extension of the type or outside it, so it can be unsure
    where this script isn't. `b.step()` can then be unsure though `b` has a
    method `step`, since nothing says what `b` is; and the error of a getter
    that gives a `@dynamicCallable` value which is called at once goes
    unnoticed;
  - whether a mark ran where the compiler's count can't be right: one below
    0, which reads as the largest, or one worked out from such a count,
    after an `if` with no `else` or one that throws in what may be a result
    builder, in a `case` reached by
    `fallthrough` from one that something left, or after a `throw` or the
    like in a `defer`; or a count of 0 in what a loop that began tests on
    each turn, a `while`'s conditions or a `for`'s `where`, where a `?:`'s
    second side and the code after a call that can throw are worked out from
    how often the loop began, or in what a `catch` tests, where they are from
    how often it matched. All of these are unsure, whatever ran;
  - that a function is a result builder's, but by the kinds of statement in
    it and the counts after its `if`s and `switch`es, so one whose counts
    fit both reads as any other;
  - which type an `.init(…)` inside a list makes: `onUse` leaves out the
    closure given to it;
  - which of the initialisers with the same labels a call means, when the
    types of the other arguments would tell: `onUse` counts the closure when
    any of them can keep it for a parameter that is surely a function's. One
    whose type nothing is known of (`content: AnyView`, `Comparator`) counts
    only when there is no such one: that is seldom a function's, so a closure
    it keeps beside one that calls its own is missed. The labels, the number
    of arguments, defaults, what can take a closure with so many inputs and
    that one never ran rule out the others. A first trailing closure is
    matched as before Swift 6 too, whatever the package's language mode;
  - that an initialiser can only call its closure when the type has it from
    a protocol's extension or another package's class, or writes the
    closure's type as an alias of a protocol or another package, or as a
    generic type: `onUse` counts the closure. Nor which
    designated initialisers another package's class has, which one under it
    must override to have its convenience ones;
  - which branch of an `#if` was compiled, but for an initialiser, which has
    a coverage entry when it was. An alias in any branch is taken to be
    there.

Names, keys, owners and paths are compared in NFC, since the scan counts two
canonically equal spellings of one (`é` as one scalar or two) as one text, as
Swift's `String` does. What Swift tells apart by its bytes stays as it is
spelled: globs, the types that are file-scoped, source text, and the paths
and module names given to a tool. Python's NFC follows the Unicode version of
its `unicodedata` (`unidata_version`): one older than Swift's leaves the
letters added since apart, which can only show as a difference in a package
that uses one of them in two spellings.

A file's `generated` is the scan's own (`files`), as are its records and
types. A scan whose `schemaVersion` is newer than this script knows
(KNOWN_SCHEMA) is refused, since it can hold fields this script would have to
check; one older than 12 is checked without the four fields, and without the
probe, and one older than 14 without 1f.

Usage:
    Scripts/coverage-check.py <package-dir> <scan.json> [--tools <bin dir>]
                              [--build <coverage build dir>] [--all]
                              [--dump <path>] [--probe <binary>]

<scan.json> is `swiftstats scan --coverage --format json` of <package-dir>,
run right before, so the build directory still holds that run's export,
profiles and test bundles. Tools are found as the collector finds them: the
toolchain of `swift -print-target-info` run in the package, its llvm-cov and
llvm-profdata when both are there, else `xcrun --find`; `--tools` names a
directory holding llvm-cov, llvm-profdata and swift instead. The test
bundles are those in `swift build --show-bin-path` of the build directory,
the targets' module names are those of `swift package describe`, run with
the build directory as its scratch path,
and each test process's profile (`<signature>.profdata`, which the collector
leaves there) is tied to the bundle whose test module's functions it ran. `--all` lists
every difference instead of the first 20 of each kind; `--dump` writes the
reimplementation's coverage report as JSON. `--probe` names a built
`coupling-probe`; without it the script builds one, in a copy in the
temporary folder (`TMPDIR`), which takes some minutes the first time and is
used again until the probe's source changes.

Exit status is 0 when every check passes, 1 when one fails, 2 on bad input.
"""

import argparse
import bisect
import glob
import hashlib
import itertools
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from collections import Counter, defaultdict

INT64_MAX = 2**63 - 1
BUILD_DIRECTORY = ".swiftstats/coverage-build"
CODE, EXPANSION, SKIPPED, GAP = 0, 1, 2, 3
LIMIT = 20
# The newest scan `schemaVersion` this script knows. 12 brought the four
# fields of ADDED_FIELDS; 13 only `conditionalReferences` on syntax type
# edges, which are no part of the coverage; 14 each record's
# `inStartedPrograms`; 15 only `leftOutPackages`, no part of it either.
KNOWN_SCHEMA = 15
# The first with `inStartedPrograms`.
STARTED_SCHEMA = 14
# The fields 1e compares only from a `schemaVersion` on.
ADDED_FIELDS = {"files": {"markers": 12, "generated": 12}, "attachments": {"onUse": 12, "generated": 12}}

NO_DATA = "no coverage data"
NOT_LINKED = "not linked into any test bundle"
EXPANSION_REASON = "macro or expansion region"
# The entry of top-level code that uses `await`, whatever its module.
ASYNC_MAIN = "async_Main"
NO_CODE = "no code region"
PAST_RECORD = "region extends past its record"


# --------------------------------------------------------------------------
# Small helpers


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(2)


def nfc(text):
    return unicodedata.normalize("NFC", text)


def nfc_bytes(text):
    """`text` in NFC by its UTF-8 bytes: the scan's order for keys, owners, paths and names (`NFC.precedes`)."""
    return nfc(text).encode("utf-8")


def in_nfc(value):
    """`value`, read from JSON, with every text in it but an object's keys in NFC."""
    if isinstance(value, str):
        return nfc(value)
    if isinstance(value, list):
        return [in_nfc(item) for item in value]
    if isinstance(value, dict):
        return {key: in_nfc(item) for key, item in value.items()}
    return value


def clamp(count):
    """A count as Int64: anything above Int64.max is saturated."""
    return min(int(count), INT64_MAX)


def clamped(count):
    """What a count that can be below 0 reads as in the export."""
    return INT64_MAX if count < 0 else clamp(count)


def run(command, cwd=None, stdin=None):
    result = subprocess.run(command, cwd=cwd, input=stdin, capture_output=True, text=True)
    if result.returncode != 0:
        fail(f"{' '.join(command[:3])} … failed ({result.returncode}):\n{result.stderr[-2000:]}")
    return result.stdout


# The line breaks of PRD §10.1's globs (U+000A to U+000D, U+0085, U+2028
# and U+2029): `**` and the folder extension stop at one, and one ending the
# path is ignored, `\r\n` counting as one.
LINE_BREAKS = "\n\x0b\x0c\r\x85\u2028\u2029"
# Any run of characters but line breaks: what `**` matches.
ANY_RUN = "[^" + LINE_BREAKS + "]*"
# One line break, or none, ending the path: PRD §10.1's end rule. A `\n`
# after `\r` is the end of `\r\n`, so it can't be the break alone.
FINAL_BREAK = "(?:\r\n|(?<!\r)\n|[\x0b\x0c\r\x85\u2028\u2029])?"


# Scalars that join the scalar before them into one Character (an extended
# grapheme cluster, UAX #29's Extend, ZWJ and SpacingMark), as far as the
# standard library, which has no grapheme segmentation, can tell: marks
# (Mn, Me, Mc, less the Mc letters UAX #29 leaves out), U+200C, U+200D, the
# halfwidth sound marks, the emoji modifiers, the tag characters, and the
# two vowel signs filed under Lo that UAX #29 counts as spacing marks.
MARK_CATEGORIES = ("Mn", "Me", "Mc")
NOT_SPACING_MARKS = set(
    "\u102b\u102c\u1038\u1062\u1063\u1064\u1067\u1068\u1069\u106a\u106b\u106c\u106d\u1083\u1087"
    "\u1088\u1089\u108a\u108b\u108c\u108f\u109a\u109b\u109c\u1a61\u1a63\u1a64\uaa7b\uaa7d"
    "\U00011720\U00011721"
)
OTHER_JOINERS = set("\u200c\u200d\uff9e\uff9f\u0e33\u0eb3")
# Scalars that join the scalar after them (UAX #29's Prepend).
PREPEND = set(
    "\u0600\u0601\u0602\u0603\u0604\u0605\u06dd\u070f\u0890\u0891\u08e2\u0d4e"
    "\U000110bd\U000110cd\U000111c2\U000111c3\U0001193f\U00011941\U00011a3a\U00011a84\U00011a85"
    "\U00011a86\U00011a87\U00011a88\U00011a89\U00011d46\U00011f02"
)


def joins_before(char):
    """Whether `char` joins the scalar before it into one Character."""
    if char in OTHER_JOINERS or "\U0001f3fb" <= char <= "\U0001f3ff" or "\U000e0020" <= char <= "\U000e007f":
        return True
    return unicodedata.category(char) in MARK_CATEGORIES and char not in NOT_SPACING_MARKS


def is_control(char):
    """Whether `char` is a control for UAX #29, which nothing joins: Cc,
    Zl, Zp and the format characters that don't join."""
    category = unicodedata.category(char)
    if category == "Cf":
        return char not in PREPEND and not joins_before(char)
    return category in ("Cc", "Zl", "Zp")


def characters(text):
    """`text` in Characters, as Swift reads it, for the joins that decide
    whether a `*`, `?`, `.` or `/` stands alone: a scalar after CR is one
    with it when it is LF; otherwise nothing joins a control or joins one;
    a mark, a joiner or a spacing mark joins the scalar before it, and a
    prepended scalar the one after it. Hangul syllables, flags and emoji
    sequences, which never hold those four, aren't joined."""
    read = []
    for char in text:
        if read:
            last = read[-1][-1]
            if last == "\r" and char == "\n":
                read[-1] += char
                continue
            if not is_control(last) and not is_control(char) and (joins_before(char) or last in PREPEND):
                read[-1] += char
                continue
        read.append(char)
    return read


def glob_regex(pattern):
    """A configuration glob (`**`, `*`, `?`) as a regular expression, read as
    PRD §10.1 says: one leading `./` and any trailing `/` are ignored, and
    every match extends to the paths under it, so `Gen*` matches
    `Generated/x.swift`. `**` and that extension stop at a line break, and
    one line break ending the path is ignored, CR LF counting as one. The
    glob is read in Characters (`characters`, an approximation of Swift's
    grapheme breaking from the standard library's Unicode data), so a `*`,
    `?` or `/` that a mark joins is ordinary text, in `./` and `**/` too;
    `?` matches one scalar of the path."""
    read = characters(pattern)
    if read[:2] == [".", "/"]:
        read = read[2:]
    while read and read[-1] == "/":
        read.pop()
    out = ""
    index = 0
    while index < len(read):
        if read[index:index + 3] == ["*", "*", "/"]:
            out += "(?:" + ANY_RUN + "/)?"
            index += 3
        elif read[index:index + 2] == ["*", "*"]:
            out += ANY_RUN
            index += 2
        elif read[index] == "*":
            out += "[^/]*"
            index += 1
        elif read[index] == "?":
            out += "[^/]"
            index += 1
        else:
            out += re.escape(read[index])
            index += 1
    return re.compile(out + "(?:/" + ANY_RUN + ")?" + FINAL_BREAK + r"\Z")


class Region:
    """One export region: start and end (line, column), the end exclusive."""

    __slots__ = ("start", "end", "count", "file_id", "expanded_id", "kind")

    def __init__(self, raw):
        self.start = (raw[0], raw[1])
        self.end = (raw[2], raw[3])
        self.count = clamp(raw[4])
        self.file_id = raw[5]
        self.expanded_id = raw[6]
        self.kind = raw[7]

    def with_count(self, count):
        return Region([*self.start, *self.end, count, self.file_id, self.expanded_id, self.kind])


# --------------------------------------------------------------------------
# llvm's SegmentBuilder and LineCoverageIterator (CoverageMapping.cpp)
#
# A segment is (line, column, count, has_count, is_region_entry, is_gap).


def build_segments(regions, combine):
    """Segments of `regions`. `combine` merges the counts of two regions of
    one range and kind: llvm sums them; a record's regions are deduplicated
    by range keeping the largest count."""
    ordered = sorted(regions, key=lambda r: (r.start, (-r.end[0], -r.end[1]), r.kind))
    combined = []
    for region in ordered:
        if combined and combined[-1].start == region.start and combined[-1].end == region.end:
            if combined[-1].kind == region.kind:
                combined[-1] = combined[-1].with_count(combine(combined[-1].count, region.count))
            continue
        combined.append(region)

    segments = []
    active = []

    def start_segment(region, location, is_entry, emit_skipped=False):
        has_count = not emit_skipped and region.kind != SKIPPED
        if segments and not is_entry and not emit_skipped:
            last = segments[-1]
            if last[3] == has_count and last[2] == region.count and not last[4]:
                return
        if has_count:
            segments.append((location[0], location[1], region.count, True, is_entry, region.kind == GAP))
        else:
            segments.append((location[0], location[1], 0, False, is_entry, False))

    def complete_until(location, first_completed):
        nonlocal active
        active = active[:first_completed] + sorted(active[first_completed:], key=lambda r: r.end)
        for index in range(first_completed + 1, len(active)):
            completed = active[index]
            segment_location = active[index - 1].end
            if location is not None and segment_location == location:
                break
            if segment_location == completed.end:
                continue
            for later in active[index + 1:]:
                if later.end == completed.end:
                    completed = later
            start_segment(completed, segment_location, False)
        last = active[-1]
        if first_completed and last.end != location:
            start_segment(active[first_completed - 1], last.end, False)
        elif not first_completed and (location is None or location != last.end):
            start_segment(last, last.end, False, True)
        del active[first_completed:]

    for index, region in enumerate(combined):
        start = region.start
        still = [r for r in active if not r.end <= start]
        done = [r for r in active if r.end <= start]
        if done:
            active = still + done
            complete_until(start, len(still))
        is_gap = region.kind == GAP
        if start == region.end:
            skipped = index + 1 == len(combined) or region.kind == SKIPPED
            start_segment(active[-1] if active else region, start, not is_gap, skipped)
            if skipped and active:
                start_segment(active[-1], start, False)
            continue
        if index + 1 == len(combined) or start != combined[index + 1].start:
            start_segment(region, start, not is_gap)
        active.append(region)
    if active:
        complete_until(None, 0)
    return segments


def segments_of(raw_segments):
    """Export file segments as (line, column, count, has_count, entry, gap)."""
    return [(s[0], s[1], clamp(s[2]), bool(s[3]), bool(s[4]), bool(s[5])) for s in raw_segments]


def malformed(export):
    """What makes SwiftStats reject the export's counts or regions, or None:
    a negative count, or a region that ends before it starts. An empty
    region is well formed."""
    for file in export["files"]:
        for segment in file["segments"]:
            if segment[2] < 0:
                return f"a segment of {file['filename']} has the count {segment[2]}"
    for function in export["functions"]:
        counts = [function["count"]] + [region[4] for region in function["regions"]]
        if min(counts) < 0:
            return f"{function['name']} has the count {min(counts)}"
        for region in function["regions"]:
            if (region[2], region[3]) < (region[0], region[1]):
                return f"a region of {function['name']} ends before it starts: {region}"
    return None


def misordered(raw_segments):
    """The first adjacent export segments whose second lies before the first
    by (line, column), or None when they are sorted. SwiftStats fails the
    collector on such a file, and line_stats would never return on it."""
    for earlier, later in zip(raw_segments, raw_segments[1:]):
        if (later[0], later[1]) < (earlier[0], earlier[1]):
            return earlier, later
    return None


def line_stats(segments):
    """llvm-cov's line rule: {line: (count, partly_run)} for mapped lines.

    A line is partly run (SwiftStats' flag, PRD §7.8) when it ran and a
    region starting on it, a counted entry that isn't a gap, has count 0.
    A gap's segment starts no region, as in llvm's `isStartOfRegion`, so it
    never makes a line partly run: an empty region inside an unrun gap
    region enters with the gap's count and flag, and doesn't count."""
    result = {}
    if not segments:
        return result
    index = 0
    wrapped = None
    current = []
    line = segments[0][0]
    while index < len(segments):
        if current:
            wrapped = current[-1]
        current = []
        while index < len(segments) and segments[index][0] == line:
            current.append(segments[index])
            index += 1
        starts = [s for s in current if not s[5] and s[3] and s[4]]
        starts_skipped = bool(current) and not current[0][3] and current[0][4]
        mapped = (not starts_skipped and ((wrapped is not None and wrapped[3]) or bool(starts)))
        mapped = mapped or any(s[4] and s[3] for s in current)
        if mapped:
            count = wrapped[2] if wrapped is not None else 0
            for segment in starts:
                count = max(count, segment[2])
            partly = count > 0 and any(segment[2] == 0 for segment in starts)
            result[line] = (count, partly)
        line += 1
    return result


def tally(counts):
    counts = list(counts)
    return {"covered": sum(1 for c in counts if c > 0), "total": len(counts)}


def deduplicated(regions):
    """Regions of one range merged into one with the largest count."""
    by_range = {}
    for region in regions:
        key = (region.start, region.end)
        if key not in by_range or region.count > by_range[key].count:
            by_range[key] = region
    return [by_range[key] for key in sorted(by_range)]


def runs(lines):
    """{line: (count, partly)} as the scan JSON's runs."""
    out = []
    for line in sorted(lines):
        count, partly = lines[line]
        if out and out[-1]["end"] + 1 == line and out[-1]["count"] == count and out[-1]["partlyRun"] == partly:
            out[-1]["end"] = line
        else:
            out.append({"count": count, "end": line, "partlyRun": partly, "start": line})
    return out


def expand_runs(file_runs):
    lines = {}
    for run_ in file_runs:
        for line in range(run_["start"], run_["end"] + 1):
            lines[line] = (run_["count"], run_["partlyRun"])
    return lines


# --------------------------------------------------------------------------
# Source reading: top-level statement lines and file-scoped types

DECLARATION_WORDS = {
    "let", "var", "func", "struct", "class", "enum", "protocol", "extension", "import", "typealias",
    "actor", "init", "deinit", "subscript", "operator", "precedencegroup", "macro", "associatedtype",
}
MODIFIER_WORDS = {
    "public", "private", "fileprivate", "internal", "open", "package", "static", "final", "nonisolated",
    "indirect", "lazy", "mutating", "nonmutating", "override", "required", "convenience", "dynamic",
    "weak", "unowned", "prefix", "postfix", "infix", "consuming", "borrowing", "distributed", "async",
    "_const",
}
# What a modifier can have in parentheses, as in `private(set)`.
MODIFIER_DETAILS = {"set", "safe", "unsafe", "nonsending"}
# The declaration words that can name a variable or a function too.
CONTEXTUAL_WORDS = {"actor", "operator", "precedencegroup", "macro", "associatedtype"}
# What follows one of them when it is a name.
NEVER_NAMES = {"(", ")", "[", "]", "{", "}", ",", ":", ";", "\"", "is", "as"}
# The declarations that can have generic parameters or a parameter list.
PARAMETERIZED = {"func", "macro", "struct", "class", "enum", "actor", "protocol", "typealias"}
DIRECTIVES = {"#if", "#elseif", "#else", "#endif", "#sourceLocation", "#warning", "#error"}
# The words that start a statement which is no expression: a `return` above ends.
STATEMENT_WORDS = {
    "guard", "while", "for", "repeat", "do", "defer", "return", "break", "continue", "fallthrough", "throw",
}
# The words that need more after them, on the next line if not on theirs.
UNFINISHED_WORDS = DECLARATION_WORDS - CONTEXTUAL_WORDS - {"init", "deinit", "subscript"} | {
    "try", "await", "throw", "if", "guard", "while", "for", "switch", "case", "in", "as", "is", "else", "where",
    "catch",
}
# The words that go on with the line before.
CONTINUATION_WORDS = {"else", "catch", "where", "as", "is", "in", "throws", "rethrows"}
OPENING, CLOSING = "([{", ")]}"
OPERATOR = re.compile(
    r"[-/=+!*%<>&|^~?.\u00a1-\u00a7\u00a9\u00ab\u00ac\u00ae\u00b0\u00b1\u00b6\u00bb\u00bf\u00d7\u00f7"
    r"\u2016\u2017\u2020-\u2027\u2030-\u203e\u2041-\u2053\u2055-\u205e\u2190-\u23ff\u2500-\u2775"
    r"\u2794-\u2bff\u2e00-\u2e7f\u3001-\u3003\u3008-\u3020\u3030]")


RAW_STRING = re.compile(r'#+"')
RAW_REGEX = re.compile(r"#+/")
HASHES = re.compile(r"#*")
# A word, or a name in backticks, which can hold brackets, quotes and spaces.
WORD = re.compile(r"[#@]?`[^`\n]*`|[#@$`]?[\w`]*")
OPERATOR_RUN = re.compile(r"[-/=+!*%<>&|^~?.]*$")
PREFIX_OPERATOR = re.compile(r"(?:^|(?<=[\s(\[{,;:]))[-/=+!*%<>&|^~?.]+$")
TRY = re.compile(r"(?<![\w.`$#@])try[!?]$")
LAST_WORD = re.compile(r"(?<![\w.`$#@])[a-z]+$")
# The keywords an expression can follow on their line; after any other word,
# `func` and `operator` included, a `/` is an operator. The second set can
# name a variable too, as in `yield /= 2`.
BEFORE_EXPRESSION = {
    "return", "in", "case", "try", "await", "if", "while", "guard", "where", "else", "switch", "throw",
}
ALSO_BEFORE_EXPRESSION = {"yield", "unsafe", "consume", "copy", "then"}


def past_comment(text, index):
    """The index just past the comment opening at `index`, a line comment's
    newline left, or None when none does."""
    if text.startswith("//", index):
        end = text.find("\n", index)
        return len(text) if end < 0 else end
    if not text.startswith("/*", index):
        return None
    depth = 0
    while index < len(text):
        if text.startswith("/*", index):
            depth += 1
            index += 2
        elif text.startswith("*/", index):
            depth -= 1
            index += 2
            if depth == 0:
                break
        else:
            index += 1
    return index


def past_escaped(text, index):
    """The index just past the name in backticks opening at `index`: what it
    holds (`opens (slowly)`) is no bracket and no separator."""
    end = text.find("`", index + 1)
    return (end if end >= 0 else index) + 1


def past_string(text, index):
    """The index just past the string literal opening at `index`, the code in
    its interpolations included."""
    hashes = HASHES.match(text, index).group(0)
    index += len(hashes)
    multiline = text.startswith('"""', index)
    if hashes and multiline:  # `#"""#` is one quote, not an opening
        multiline = '"' + hashes not in text[index + 1:].partition("\n")[0]
    closing = ('"""' if multiline else '"') + hashes
    escape = "\\" + hashes
    index += len(closing) - len(hashes)
    while index < len(text) and not text.startswith(closing, index):
        if text.startswith(escape, index):
            index += len(escape)
            index = past_interpolation(text, index) if text.startswith("(", index) else index + 1
        else:
            index += 1
    return index + len(closing)


def past_interpolation(text, index):
    """The index just past the parenthesis opening at `index`."""
    depth = 0
    code = index
    while index < len(text):
        if end := past_comment(text, index):
            index = end
            continue
        char = text[index]
        depth += {"(": 1, ")": -1}.get(char, 0)
        index = past_literal(text, index, code) or index + 1
        if depth == 0:
            break
        if not char.isspace():
            code = index
    return index


def expression_starts(text, index, code):
    """Whether an expression can start at `index`, where `code` is the index
    just past the last code before it: that code is on an earlier line, or is
    no operand (`count /= 2`) and declares no operator (`func /(`)."""
    if "\n" in text[code:index]:
        return True
    before = text[text.rfind("\n", 0, code) + 1:code]
    if code == index:  # a prefix operator, as in `!/x/`
        before = PREFIX_OPERATOR.sub("", before)
    before = before.rstrip()
    if not before or before[-1] in "([{,;:" or TRY.search(before):
        return True
    left = OPERATOR_RUN.sub("", before)
    if left != before:  # `a = `, `a ?? ` and `a ? `, not `a! `
        return not left or left[-1] in " \t\r([{,;:"
    word = LAST_WORD.search(before)
    if word is None:
        return False
    return word.group(0) in BEFORE_EXPRESSION or (
        word.group(0) in ALSO_BEFORE_EXPRESSION and code < index and text[index + 1:index + 2] != "=")


def past_regex(text, index, code):
    """The index just past the regex literal opening at `index`, or None when
    the `/` there is an operator; `code` as in `expression_starts`. As in
    swiftc, a bare literal starts where an expression can, ends on its line
    and at no comment's opening, has no space just inside either `/` and no
    unmatched `)`; one with an unmatched `(` doesn't compile."""
    hashes = HASHES.match(text, index).group(0)
    start = index + len(hashes) + 1
    if hashes:
        end = re.compile(r"(?:\\.|[^\\])*?/" + hashes, re.DOTALL).match(text, start)
        return end.end() if end else None
    if text[start:start + 1] in ("", " ", "\t", "\r", "\n") or not expression_starts(text, index, code):
        return None
    groups = classes = 0
    quoted = spaced = False
    index = start
    while index < len(text) and text[index] not in "\r\n":
        char = text[index]
        if char == "/":
            ends = groups == 0 and not spaced and text[index + 1:index + 2] not in ("/", "*")
            return index + 1 if ends else None
        spaced = char in " \t"
        if char == "\\":
            index += 1
            quoted = {"Q": True, "E": False}.get(text[index:index + 1], quoted)
        elif quoted:
            pass
        elif char == "[":
            classes += 1
        elif char == "]":
            classes = max(0, classes - 1)
        elif char == "(" and not classes:
            groups += 1
        elif char == ")" and not classes:
            if groups == 0:
                return None
            groups -= 1
        index += 1
    return None


def past_literal(text, index, code):
    """The index just past the string, regex literal or name in backticks
    opening at `index`, or None when none does; `code` as in
    `expression_starts`."""
    char = text[index]
    if char == "`":
        return past_escaped(text, index)
    if char == '"' or (char == "#" and RAW_STRING.match(text, index)):
        return past_string(text, index)
    if char == "/" or (char == "#" and RAW_REGEX.match(text, index)):
        return past_regex(text, index, code)
    return None


def tokens(text):
    """(line, token, start, end) of each token of Swift source, the last two
    its place in `text`: a string or a regex literal is the token `"` (two
    when it spans lines, one for each end), a name in backticks is one token,
    and any other punctuation is a token a character. Comments are skipped."""
    out = []
    line = 1
    index = code = 0  # `code` is just past the last token
    if text.startswith("#!"):
        index = text.find("\n") if "\n" in text else len(text)
    while index < len(text):
        char = text[index]
        if char in " \t\r\n\f\v\0\u00a0\ufeff":
            line += char == "\n"
            index += 1
            continue
        if end := past_comment(text, index):
            line += text.count("\n", index, end)
            index = end
            continue
        start = index
        if char != "`" and (end := past_literal(text, index, code)):
            out.append((line, '"', start, end))
            if "\n" in text[start:end]:
                line += text.count("\n", start, end)
                out.append((line, '"', end, end))
            index = end
        else:
            word = WORD.match(text, index).group(0) if char.isalnum() or char in "_#@$`" else ""
            index += max(1, len(word))
            out.append((line, word or char, start, index))
        code = index
    return out


def past_brackets(toks, position):
    """The position just past the group that opens at `position`, or
    `position` when none does."""
    depth = 0
    for index in range(position, len(toks)):
        depth += toks[index][1] in OPENING
        depth -= toks[index][1] in CLOSING
        if depth == 0:
            return index + (index > position)
    return len(toks)


def past_generics(toks, position):
    """`past_brackets` for the `<…>` written against the token before it."""
    if [t[1] for t in toks[position:position + 1]] != ["<"] or toks[position][2] != toks[position - 1][3]:
        return position
    depth = 0
    for index in range(position, len(toks)):
        arrow = toks[index - 1][1] == "-" and toks[index - 1][3] == toks[index][2]
        depth += {"<": 1, ">": -1 + arrow}.get(toks[index][1], 0)
        if depth == 0:
            return index + 1
    return len(toks)


def introducer(toks, position):
    """The position of the first token from `position` on that is in no
    attribute and is no modifier, and whether that starts a declaration.
    Most of the words are plain names in other places (`open(path)`)."""
    while position < len(toks):
        word = toks[position][1]
        after = [t[1] for t in toks[position + 1:position + 4]]
        if word[0] == "@":
            position += 1
            while toks[position:] and toks[position][1] in ".:":  # `@Module.Name`, `@Module::Name`
                position += 2 if toks[position][1] == "." else 3
            position = past_generics(toks, position)
            if toks[position:] and toks[position][1] == "(":
                position = past_brackets(toks, position)
        elif word not in MODIFIER_WORDS:
            is_named = after[:1] and after[0] not in NEVER_NAMES and (
                word == "operator" or not OPERATOR.match(after[0]))
            return position, word in DECLARATION_WORDS and (word not in CONTEXTUAL_WORDS or bool(is_named))
        elif after[:1] == ["("] and after[2:] == [")"] and after[1] in MODIFIER_DETAILS:
            position += 4
        else:
            position += 1
    return len(toks), False


def is_statement(item):
    """Whether the tokens `item` are a statement: no declaration, compiler
    directive or use of a declaration macro (`#Preview { … }`)."""
    item = item[:-1] if item[-1][1] == ";" else item
    if not item:
        return False
    position, declares = introducer(item, 0)
    if declares or (position == len(item) and item[0][1][0] == "@"):
        return False
    if position == len(item) or item[position][1][0] != "#":
        return True
    if item[position][1] in DIRECTIVES:
        return False
    position = past_generics(item, position + 1)
    if item[position:] and item[position][1] == "(":
        position = past_brackets(item, position)
    while [t[1] for t in item[position:position + 1]] == ["{"]:
        position = past_brackets(item, position)
        if [t[1] for t in item[position + 1:position + 3]] == [":", "{"]:
            position += 2
    return position < len(item)


def goes_on(toks, first, position):
    """Whether the statement or declaration that starts at `first` goes on
    with the token at `position`, the first of its line. As in swiftc, an
    operator joins two lines when it has a space or a line's end on both
    sides, or on neither; `Int?` and `1...` end a line, `-x` starts one."""
    def spelled(index):
        return toks[index][1] if first <= index < len(toks) else ""

    def touches(index):
        """Whether the tokens before and at `index` have nothing between them."""
        return first < index < len(toks) and toks[index - 1][3] == toks[index][2]

    last, following = spelled(position - 1), spelled(position)
    if spelled(first) in DIRECTIVES:
        return spelled(position - 2) + last in ("&&", "||") or following + spelled(position + 1) in ("&&", "||")
    if following in DIRECTIVES:
        return following == "#if" and is_chained(toks, position)
    introduced, declares = introducer(toks[first:position], 0)
    introduced += first
    if introduced == position and (  # only attributes and modifiers so far
            spelled(first)[0] == "@" or following[0] == "@" or following in MODIFIER_WORDS | DECLARATION_WORDS):
        return True
    word = spelled(introduced) if declares else ""
    if word == "operator":
        return following in ":{" or last in ":,"
    if following in "(<" and word in PARAMETERIZED:  # nothing but its name so far?
        ended_by = {"("} if word in ("func", "macro") else {"{", "="}
        if ended_by.isdisjoint(t[1] for t in toks[introduced:position]):
            return True

    # What the line before ends with.
    if last in ",:\\":
        return True
    if OPERATOR.match(last):
        start = position - 1
        while OPERATOR.match(spelled(start - 1)) and touches(start):
            start -= 1
        run = "".join(spelled(index) for index in range(start, position))
        is_postfix = touches(start) and spelled(start - 1) not in OPENING + ",;:"
        if run[0] == ">" and start > first and toks[start - 1][0] < toks[start][0]:
            # Alone on its line: the end of generics split over lines, or an operator.
            is_postfix = any(past_generics(toks, index) == start + 1 for index in range(first + 1, start))
        if not is_postfix or run in ("=", "->", ".") or run[-1] == "<":
            return True
        if run in ("?", "!") and spelled(start - 1) in ("try", "as") and spelled(start - 2) != ".":
            return True
    elif spelled(position - 2) != ".":
        if last == "return":
            return following not in STATEMENT_WORDS and not introducer(toks, position)[1]
        if last in UNFINISHED_WORDS or last[0] == "@":
            return True
    if last == ")":  # as in `@convention(c)`, before the type it goes with
        depth = 1
        opening = position - 2
        while depth and opening > first:
            depth += (spelled(opening) in CLOSING) - (spelled(opening) in OPENING)
            opening -= 1
        if spelled(opening)[:1] == "@" and touches(opening + 1):
            return True

    # What the next line starts with.
    if following in CONTINUATION_WORDS or following in ",:;{":
        return True
    if last == "}" and spelled(position + 1) == ":" and spelled(position + 2) == "{":
        return True
    if following == "async":
        after = spelled(position + 1)
        return after in ("throws", "rethrows", "-") or (word == "func" and last == ")" and after not in ("let", "var"))
    if following == "while":
        start = first + 2 * (spelled(first + 1) == ":")  # past a label
        return spelled(start) == "repeat" and past_brackets(toks, start + 1) == position
    if not OPERATOR.match(following):
        return False
    end = position + 1
    while OPERATOR.match(spelled(end)) and touches(end):
        end += 1
    run = "".join(spelled(index) for index in range(position, end))
    is_prefix = touches(end) and spelled(end) not in CLOSING + ",;:"
    return not is_prefix or run in ("=", "->", ".") or run[0] in "?>"


def is_chained(toks, position):
    """Whether the `#if` at `position` is inside a chain of members: the
    line after its condition starts with `.name`."""
    end = position + 1
    while end < len(toks) and (toks[end][0] == toks[end - 1][0] or goes_on(toks, position, end)):
        end += 1
    words = [t[1] for t in toks[end:end + 2]]
    if words[:1] == ["#if"]:
        return is_chained(toks, end)
    return len(words) == 2 and words[0] == "." and WORD.fullmatch(words[1]) is not None


def top_level_items(text):
    """The tokens of each statement, declaration and compiler directive at
    the top level of a file, those in an `#if` included."""
    toks = tokens(text)
    items = []
    first = depth = chained = 0
    for position, (_, token, start, _) in enumerate(toks):
        if depth == 0 and first < position:
            starts_line = "\n" in text[toks[position - 1][3]:start]
            if chained:
                chained += {"#if": 1, "#endif": -1}.get(token, 0)
            elif starts_line and goes_on(toks, first, position):
                chained += token == "#if"
            elif starts_line:
                items.append(toks[first:position])
                first = position
        if token == ";" and depth == 0:
            items.append(toks[first:position + 1])
            first = position + 1
        depth += (token in OPENING) - (token in CLOSING)
    items.append(toks[first:])
    return [item for item in items if item]


def statement_lines(text):
    """The lines of a file's top-level statements, each from its first token
    to its last; declarations and compiler directives are not statements."""
    lines = set()
    for item in top_level_items(text):
        if is_statement(item):
            lines.update(range(item[0][0], item[-1][0] + 1))
    return lines


def file_scoped_paths(types, source):
    """Dotted paths of the types a file declares private or fileprivate,
    directly or by nesting in one (a private extension makes the types in
    it file-scoped, not the extended type)."""
    lines = source.split("\n")
    paths = set()
    private_extensions = []

    def modifiers_of(record):
        start = record["range"]["start"]
        first = lines[start["line"] - 1].encode("utf-8")[start["column"] - 1:].decode("utf-8", "replace")
        text = "\n".join([first] + lines[start["line"]:start["line"] + 4])
        # A name in backticks, a string or a comment can hold any of these words.
        text = " ".join("``" if "`" in token[1] else token[1] for token in tokens(text))
        match = re.search(r"\b(struct|class|enum|actor|protocol|extension)\b", text)
        prefix = text[:match.start()] if match else ""
        prefix = re.sub(r"\b(private|fileprivate)\s*\(\s*set\s*\)", "", prefix)
        return re.search(r"\b(private|fileprivate)\b", prefix) is not None

    def contains(outer, inner):
        o_start = (outer["range"]["start"]["line"], outer["range"]["start"]["column"])
        o_end = (outer["range"]["end"]["line"], outer["range"]["end"]["column"])
        i_start = (inner["range"]["start"]["line"], inner["range"]["start"]["column"])
        return o_start < i_start <= o_end

    ordered = sorted(
        (t for t in types if not t.get("isLocal")),
        key=lambda t: (t["range"]["start"]["line"], t["range"]["start"]["column"]),
    )
    for record in ordered:
        if record["kind"] == "extension":
            if modifiers_of(record):
                private_extensions.append(record)
            continue
        scoped = (
            modifiers_of(record)
            or is_file_scoped(record["name"], paths)
            or any(contains(extension, record) for extension in private_extensions)
        )
        if scoped:
            paths.add(record["name"])
    return paths


def is_file_scoped(name, paths):
    prefix = ""
    for component in name.split("."):
        prefix = component if not prefix else prefix + "." + component
        if prefix in paths:
            return True
    return False


# --------------------------------------------------------------------------
# Inputs


class Package:
    """The scan, the export and where the tools and build products are."""

    def __init__(self, root, scan_path, build, tools):
        self.root = os.path.abspath(root)
        self.real_root = os.path.realpath(root)
        with open(scan_path) as handle:
            spelled = json.load(handle)
        self.scan = in_nfc(spelled)
        self.schema = self.scan.get("schemaVersion")
        if type(self.schema) is not int:  # `true` is an int to Python
            fail(f"{scan_path} has no schemaVersion that is a whole number ({self.schema!r}); it isn't a "
                 "`swiftstats scan --format json`")
        if self.schema > KNOWN_SCHEMA:
            fail(f"{scan_path} has schemaVersion {self.schema}, and this script knows up to {KNOWN_SCHEMA}: read what "
                 "the new version brought to `coverage` in Docs/PRD.md, teach this script to check it, and raise "
                 "KNOWN_SCHEMA")
        self.coverage = self.scan.get("coverage")
        if self.coverage is None:
            fail(f"{scan_path} has no coverage report; run `swiftstats scan --coverage --format json`")
        self.build = os.path.abspath(build or os.path.join(self.root, BUILD_DIRECTORY))
        export_path = os.path.join(self.build, "swiftstats-export.json")
        self.profdata = os.path.join(self.build, "swiftstats.profdata")
        with open(export_path) as handle:
            document = json.load(handle)
        if document.get("type") != "llvm.coverage.json.export" or document.get("version") != "3.0.1":
            fail(f"{export_path} is not an llvm-cov 3.0.1 export")
        if len(document["data"]) != 1:
            fail(f"{export_path} holds {len(document['data'])} data elements")
        self.export = document["data"][0]
        for file in self.export["files"]:
            pair = misordered(file["segments"])
            if pair is not None:
                earlier, later = pair
                fail(f"{export_path}: the segments of {file['filename']} go back "
                     f"({later[0]}:{later[1]} after {earlier[0]}:{earlier[1]}), which SwiftStats rejects")
        problem = malformed(self.export)
        if problem is not None:
            fail(f"{export_path}: {problem}, which SwiftStats rejects")
        self.tools = tools or self.find_tools()
        self.spelled_modules = self.find_modules()
        self.modules = in_nfc(self.spelled_modules)
        self.bundles = self.find_bundles()

        self.records = [r for r in self.scan["records"] if r["role"] == "production"]
        self.records_by_file = defaultdict(list)
        for record in self.records:
            self.records_by_file[record["file"]].append(record)
        self.record_by_key = {r["key"]: r for r in self.records}
        self.types_by_file = defaultdict(list)
        for record in self.scan.get("types", []):
            self.types_by_file[record["file"]].append(record)
        # What goes by its bytes stays as the scan spells it: a type's name
        # when it says which types are file-scoped, a path to open, a glob.
        for record, raw in zip(self.scan.get("types", []), spelled.get("types", [])):
            record["spelledName"] = raw["name"]
        self.spelled_paths = {nfc(f["path"]): f["path"] for f in spelled["files"]}
        self.spelled_targets = {nfc(t["name"]): t["name"] for t in spelled["targets"]}
        self.parsed = set(self.spelled_paths)
        self.excluded_files = set(self.scan.get("configuration", {}).get("excludedFiles", []))
        self.excluded_globs = [glob_regex(p) for p in spelled.get("configuration", {}).get("excluded", [])]
        self.targets = sorted(
            ((self.directory(t["path"]), t) for t in self.scan["targets"]),
            key=lambda pair: (-len(pair[0]), pair[0]),
        )
        self.root_spellings = [nfc(spelling) for spelling in self.spellings(self.root)]
        self.build_spellings = sorted(
            {spelling + "/" + BUILD_DIRECTORY for spelling in self.root_spellings}
            | {nfc(spelling) for spelling in self.spellings(self.build)},
            key=lambda s: (-len(s), s),
        )
        accessor_parents = {r["key"].rsplit(" / {", 1)[0] for r in self.records
                            if r["kind"] == "accessor" and " / {" in r["key"]}
        self.containers = {r["key"] for r in self.records if r["kind"] == "subscript" and r["key"] in accessor_parents}
        self.entered = set()  # keys of records with an entry that isn't a closure in them, set by check 1d
        self.extended = {}  # (file, an extension's type as written) -> the type it is, with its module
        # Paths of types as demangled names have them, with and without their module.
        self.nominal = {f"Swift.{name}" for name in SUGARED}
        self.aliases = None
        self.sources = {}
        self.statement_cache = {}
        self.scoped_cache = {}
        self.add_declared_types()

    def add_declared_types(self):
        """Adds the types declared outside extensions to `nominal`: the path
        of one in an extension can start with an alias."""
        declared = defaultdict(set)
        for record in self.scan.get("types", []):
            if record["kind"] != "extension" and not record.get("isLocal"):
                declared[written_path(record["name"])].add(self.modules[record["module"]])
        for path in declared:
            parts = path.split(".")
            if all(".".join(parts[:end]) in declared for end in range(1, len(parts))):
                self.add_nominal((path, module) for module in declared[parts[0]])

    def add_nominal(self, types):
        for path, module in types:
            self.nominal |= {path, f"{module}.{path}"}

    def depth_in_extension(self, record):
        """How many types are around `record` inside the extension it is in;
        None when it is in no extension. Local types don't count."""
        start = position(record["range"]["start"])
        around = [t for t in self.types_by_file[record["file"]] if not t.get("isLocal")
                  and record_range(t)[0] <= start < record_range(t)[1]]
        return len(around) - 1 if any(t["kind"] == "extension" for t in around) else None

    def alias_targets(self, path):
        """The paths `path` can stand for when one of its names is a type
        alias declared somewhere in the package."""
        if self.aliases is None:
            self.aliases = defaultdict(set)
            for file in sorted(self.parsed):
                text = nfc(re.sub(r"//[^\n]*|/\*.*?\*/", " ", self.source(file), flags=re.DOTALL))
                for name, target in ALIAS.findall(re.sub(r"(?<!\s)\s+(?=\.)", "", text)):
                    target = re.split(r"\swhere\s", target)[0].strip()
                    # One that goes on after the line can stand for any type.
                    is_whole = all(target.count(a) == target.count(b) for a, b in ("()", "[]"))
                    is_whole = is_whole and target.count("<") == target.replace("->", "").count(">")
                    self.aliases[plain_names(name)].add(written_path(target) if is_whole else "")
        names = path.split(".")
        return {".".join([target] + names[index + 1:])
                for index, name in enumerate(names) for target in self.aliases.get(name, ())}

    def has_top_level_code(self, record):
        """Whether the globals of `record`'s file are set by top-level code:
        it is `main.swift`, holds statements, or is its module's only file."""
        return (os.path.basename(record["file"]) == "main.swift"
                or any(r["kind"] == "topLevel" for r in self.records_by_file[record["file"]])
                or {r["file"] for r in self.records if r["module"] == record["module"]} == {record["file"]})

    @staticmethod
    def directory(path):
        path = path[2:] if path.startswith("./") else path
        if path in ("", "."):
            return ""
        return path if path.endswith("/") else path + "/"

    @staticmethod
    def spellings(path):
        found = {os.path.abspath(path), os.path.realpath(path)}
        for spelling in list(found):
            if spelling.startswith("/private/"):
                found.add(spelling[len("/private"):])
            elif re.match(r"/(var|tmp|etc)/", spelling):
                found.add("/private" + spelling)
        return sorted(found, key=lambda s: (-len(s), s))

    def find_tools(self):
        info = json.loads(run(["swift", "-print-target-info"], cwd=self.root))
        toolchain = os.path.realpath(os.path.join(info["paths"]["runtimeResourcePath"], "..", "..", "bin"))
        tools = {"swift": os.path.join(toolchain, "swift")}
        if all(os.access(os.path.join(toolchain, name), os.X_OK) for name in ("llvm-cov", "llvm-profdata")):
            tools["llvm-cov"] = os.path.join(toolchain, "llvm-cov")
            tools["llvm-profdata"] = os.path.join(toolchain, "llvm-profdata")
        else:
            tools["llvm-cov"] = run(["xcrun", "--find", "llvm-cov"]).strip()
            tools["llvm-profdata"] = run(["xcrun", "--find", "llvm-profdata"]).strip()
        return tools

    def find_modules(self):
        """{target name: module name}, as SwiftPM describes the package, the
        module names as they are spelled, for the compiler."""
        described = json.loads(run([self.tools["swift"], "package", "--scratch-path", self.build,
                                    "describe", "--type", "json"], cwd=self.root))
        found = {nfc(target["name"]): target["c99name"] for target in described["targets"]}
        missing = sorted({target["name"] for target in self.scan["targets"]} - set(found))
        if missing:
            fail(f"`swift package describe` lists no target {', '.join(missing)}, which the scan has")
        return found

    def find_bundles(self):
        """{bundle name: executable} of the test bundles the build made."""
        binaries = run([self.tools["swift"], "build", "--show-bin-path", "--scratch-path", self.build,
                        "--enable-code-coverage"], cwd=self.root).strip()
        found = {}
        for path in sorted(glob.glob(os.path.join(binaries, "*.xctest"))):
            name = os.path.basename(path)[: -len(".xctest")]
            executable = os.path.join(path, "Contents", "MacOS", name)
            if os.path.exists(executable):
                found.setdefault(nfc(name), os.path.realpath(executable))
        if not found:
            fail(f"no test bundle under {self.build}")
        return dict(sorted(found.items()))

    def objects(self):
        """llvm-cov's object arguments: the first bundle, then -object each other."""
        paths = list(self.bundles.values())
        arguments = [paths[0]]
        for path in paths[1:]:
            arguments += ["-object", path]
        return arguments

    def source(self, path):
        if path not in self.sources:
            spelled = self.spelled_paths.get(path, path)
            with open(os.path.join(self.root, spelled), encoding="utf-8", errors="replace") as handle:
                self.sources[path] = handle.read()
        return self.sources[path]

    def statement_lines(self, path):
        if path not in self.statement_cache:
            self.statement_cache[path] = statement_lines(self.source(path))
        return self.statement_cache[path]

    def type_owner(self, record):
        """How an attachment names a type: `<module>::<name>`, plus
        ` @ <file>` for a file-scoped type, which goes by its name's bytes."""
        owner = f"{record['module']}::{record['name']}"
        if record.get("isLocal"):
            return owner
        path = record["file"]
        if path not in self.scoped_cache:
            types = [{**t, "name": t["spelledName"]} for t in self.types_by_file[path]]
            self.scoped_cache[path] = file_scoped_paths(types, self.source(path))
        return owner + " @ " + path if is_file_scoped(record["spelledName"], self.scoped_cache[path]) else owner

    def relative(self, path, spellings):
        for spelling in spellings:
            prefix = spelling.rstrip("/") + "/"
            if path.startswith(prefix):
                return path[len(prefix):]
        return None

    def classify(self, filename):
        """(class, relative path, module, reason) of an export file, its path
        in NFC. Only a glob reads the path as the export spells it."""
        spelled, filename = filename, nfc(filename)
        if self.relative(filename, self.build_spellings) is not None:
            return ("build", None, None, None)
        path = self.relative(filename, self.root_spellings)
        if path is None:
            return ("outsideRoot", None, None, None)
        if path.startswith(".build/"):
            return ("build", None, None, None)
        target = next((t for prefix, t in self.targets if path.startswith(prefix)), None)
        if target is not None and target["isTest"]:
            return ("testFile", path, target["name"], None)
        if not path.endswith(".swift"):
            return ("otherLanguage", None, None, None)
        if target is None:
            return ("otherPackage", None, None, None)
        if path in self.parsed:
            return ("kept", path, target["name"], None)
        spelled = "/".join(spelled.split("/")[-path.count("/") - 1:])
        excluded = path in self.excluded_files or any(g.match(spelled) for g in self.excluded_globs)
        return ("unmapped", path, target["name"], "excluded" if excluded else "not parsed")


# --------------------------------------------------------------------------
# The mapping, reimplemented from the design (section 2)


def position(point):
    return (point["line"], point["column"])


def record_range(record):
    return position(record["range"]["start"]), position(record["range"]["end"])


# --------------------------------------------------------------------------
# Crash marks: the force unwraps, `try!` and `as!` a line's count doesn't
# settle (PRD §7.8, "Figures"), and the regions using an instance runs
# ("JSON", `onUse`). What the compiler counts, and with which counter, was
# read from `swiftc -emit-silgen -profile-coverage-mapping`, whose coverage
# maps give each region's counter as an expression.

# The spans whose code the compiler counts, if at all, in entries of its own:
# no region around one counts what is in it.
SCOPES = {"body", "closure", "default argument", "initial value"}
# The code with a counter of its own, which is right whatever ran before it.
COUNTED = {"then", "guard else", "loop body", "repeat body", "repeat condition", "switch case", "catch body",
           "ternary then"}
# The code whose count is worked out from the count before the statement.
WORKED_OUT = {"otherwise", "ternary else"}
# The code the compiler counts with the code before it, which can run alone.
SKIPPABLE = {"skipped", "later condition", "for filter", "catch item"}
# The standard library's operators, none of which throws.
STANDARD_OPERATORS = set("""+ - * / % &+ &- &* += -= *= /= %= &+= &-= &*= & | ^ ~ << >> &<< &>> &= |= ^= <<= >>= &<<= &>>=
                            == != < > <= >= === !== ~= && || ! ?? ..< ...""".split())
# The spans that hold statements.
BLOCKS = {"body", "closure", "then", "otherwise", "guard else", "loop body", "repeat body", "do body", "catch body",
          "switch case", "defer body"}
# The spans that say what a name means, not where code is: no region starts or
# ends with one for its sake.
NAMING = {"async let", "local name", "local alias", "type body"}
# Types that no closure can be given for.
NO_FUNCTIONS = set("""Array Bool CGFloat CGPoint CGRect CGSize Character ClosedRange Data Date Decimal Dictionary Double
                      Duration Error Float IndexPath Int Int8 Int16 Int32 Int64 Never Range Result Selector Set
                      StaticString String Substring TimeInterval UInt UInt8 UInt16 UInt32 UInt64 URL URLRequest UUID
                      Void""".split())
# How an entry's name ends when it is a closure's, and an autoclosure's.
CLOSURE = re.compile(r"fU\d*_$")
AUTOCLOSURE = re.compile(r"fu\d*_$")


class Span:
    """A piece of syntax the probe found: its kind and place, and the name,
    label, partner, flag, modifiers, count, arguments (the labels of a
    call's, in order) and inputs (of those that are closures, None for
    another) `SpanKind.swift` gives it."""

    __slots__ = ("kind", "start", "end", "name", "label", "partner", "flag", "modifiers", "count", "arguments",
                 "inputs")

    def __init__(self, raw):
        raw = in_nfc(raw)
        self.kind = raw["kind"]
        self.start = position(raw["start"])
        self.end = position(raw["end"])
        self.name = raw.get("name")
        self.label = raw.get("label")
        self.partner = position(raw["partner"]) if raw.get("partner") else None
        self.flag = raw["flag"]
        self.modifiers = raw.get("modifiers", "").split()
        self.count = raw.get("count")
        self.arguments = raw.get("arguments", "").split(":")[:-1]
        self.inputs = [int(count) if count else None for count in raw.get("inputs", "").split(":")[:-1]]

    def holds(self, point):
        return self.start <= point < self.end

    def order(self):
        """Sorts an outer span before those in it. The only spans of one
        range whose order matters are an initial value and its closure."""
        return self.start, _negated(self.end), self.kind == "closure"

    def surrounds(self, other):
        return self is not other and self.start <= other.start and other.end <= self.end


class Entry:
    """An export entry's code regions in its file, from the first's start to
    the last end: a function's first region holds the others, but top-level
    code has a region for each statement."""

    __slots__ = ("name", "code", "start", "end")

    def __init__(self, name, code):
        self.name = name
        self.code = code
        self.start = min(r.start for r in code)
        self.end = max(r.end for r in code)


class Counted:
    """What the compiler counts some code with: the statements around it,
    each with whether the code's count is worked out from another than the
    statement's, and the stretches of code that come before it."""

    def __init__(self):
        self.statements = []
        self.stretches = []
        self.can_skip = False  # it can be counted without running
        self.label = None  # the `case` label it is in
        self.tester = None  # where the loop starts that tests it on each turn, or the `do` whose `catch` does

    def add(self, other, is_worked_out):
        """Adds what the code that `other` is for is counted with."""
        self.statements += [(statement, is_worked_out or is_other) for statement, is_other in other.statements]
        self.stretches += other.stretches
        self.can_skip = self.can_skip or other.can_skip


class SourceMarks:
    """One file's syntax beside its entries: whether each crash mark ran."""

    def __init__(self, spans, entries, inactive, getters):
        """`inactive` holds the ranges the compiler skipped, whose code
        neither leaves a function nor throws, and `getters` are those the
        package declares with `get throws`, as this file sees them."""
        self.spans = [s for s in spans if not any(start <= s.start < end for start, end in inactive)]
        self.entries = entries
        self.getters = getters
        # No region starts at a `!` or a name's place for its sake.
        self.starts = {s.start for s in self.spans if s.kind != "mark" and s.kind not in NAMING}
        self.by_kind = defaultdict(list)
        for span in self.spans:
            self.by_kind[span.kind].append(span)
        self.scopes = sorted(self.of(SCOPES), key=Span.order)  # an outer one before those in it
        self.scope_starts = [s.start for s in self.scopes]
        self.outer = {}  # scope -> the one around it
        for index, span in enumerate(self.scopes):
            around = self.scopes[index - 1] if index else None
            while around is not None and not around.surrounds(span):
                around = self.outer[around]
            self.outer[span] = around
        self.calm = {}
        self.uncounted = {}
        self.falls = None  # `case` -> the `fallthrough`s that go on in it
        self.lone = {}  # scope -> the last blocks of its `if`s with no `else`
        self.allowed = {}  # scope -> whether it may be a result builder's, by its statements
        self.builders = {}  # scope -> whether it is a result builder's
        self.parents = {}  # span -> the block it is right in
        self.blocks = {}  # statement -> the blocks of the `if` or `switch` it ends with

    def of(self, kinds):
        return [s for kind in sorted(kinds) for s in self.by_kind[kind]]

    @staticmethod
    def innermost(spans):
        return max(spans, key=Span.order, default=None)

    def scope(self, point):
        """The innermost span of SCOPES holding `point`. Of an initial value
        and the closure that is all of it, the closure."""
        index = bisect.bisect_right(self.scope_starts, point)
        found = self.scopes[index - 1] if index else None
        while found is not None and not found.holds(point):
            found = self.outer[found]
        return found

    @staticmethod
    def region_at(point, entries):
        """The innermost region holding `point`, with its entry. Of regions
        with one range, such as an initial value's and that of the closure
        that is all of it, the innermost closure's says; else the largest
        count, as for a record's regions."""
        def rank(found):
            region, entry = found
            depth = len(entry.name) if CLOSURE.search(entry.name) else 0
            return region.start, _negated(region.end), depth, region.count
        holding = [(r, e) for e in entries if e.start <= point < e.end for r in e.code if r.start <= point < r.end]
        return max(holding, key=rank, default=(None, None))

    def verdict(self, point):
        """`ran`, `unrun`, `uncounted` (no region counts the code there) or
        `unsure` (its region counts more than it, or its count is wrong)."""
        scope = self.scope(point)
        entries = self.entries
        if scope is not None:
            entries = [e for e in entries if scope.start <= e.start and e.end <= scope.end]
        region, entry = self.region_at(point, entries)
        if region is None:
            # The compiler leaves out what no code reaches, too.
            region, _ = self.region_at(point, self.entries)
            return "uncounted" if region is None or region.count > 0 else "unrun"
        since = self.counted_with(point, entry)
        if since.label is not None:
            # The case's region counts its body, not its label.
            return "unrun" if self.verdict(since.label.partner) == "unrun" else "unsure"
        is_calm = scope is not None and scope.start == entry.start and self.is_calm(scope)
        if any(self.is_doubtful(statement, is_worked_out, is_calm, point, region, entry)
               for statement, is_worked_out in since.statements):
            return "unsure"
        if region.count == 0:
            began, _ = self.region_at(since.tester, [entry]) if since.tester else (None, None)
            return "unsure" if began is not None and began.count > 0 else "unrun"
        if region.count >= INT64_MAX:
            return "unsure"  # a count below 0, or one no program can come to
        can_skip = since.can_skip or any(self.error_skips(error, since.stretches, point, region, entry)
                                         for error in self.errors(entry))
        return "unsure" if can_skip else "ran"

    def counted_with(self, point, entry):
        """What the compiler counts the code at `point` with."""
        found = Counted()
        around = [s for s in self.spans if s.holds(point) and entry.start <= s.start and s.end <= entry.end]
        around.sort(key=Span.order)
        deferred = min((i for i, s in enumerate(around) if s.kind == "defer body"), default=len(around))
        start = entry.start
        is_worked_out = False  # from another count than its statement's
        is_unrun = False
        for index in range(len(around) - 1, -1, -1):
            span = around[index]
            in_defer = index > deferred
            if span.kind == "statement":
                found.statements.append((span, is_worked_out))
            if span.kind == "tested":
                found.tester = found.tester or span.partner
            if span.kind in SKIPPABLE:
                found.can_skip = True
            elif span.kind == "case label" and not in_defer:
                found.label = span
                break
            elif in_defer:
                # The compiler starts no region in a `defer`.
                found.can_skip = found.can_skip or span.kind in (COUNTED | WORKED_OUT) - {"repeat body",
                                                                                         "repeat condition"}
            elif span.kind == "repeat condition":
                start = span.partner
                found.can_skip = found.can_skip or self.skips_condition(start)
                break
            elif span.kind in COUNTED:
                start = span.start
                for word in self.falls_into(span):
                    # The case has its own count and the count there.
                    found.add(self.counted_with(word.start, entry), is_worked_out)
                is_unrun = span.kind == "switch case" and self.is_unrun(span)
                break
            is_worked_out = is_worked_out or span.kind in WORKED_OUT
        found.can_skip = found.can_skip or self.leaves_defer(point, entry)
        if not is_unrun:  # nothing was thrown in a case that never ran
            found.stretches.append((start, point))
        return found

    def falls_into(self, case):
        """The `fallthrough`s that go on in `case`."""
        if self.falls is None:
            self.falls = defaultdict(list)
            for word in self.of({"fallthrough"}):
                left = self.case(word)
                after = [s for s in self.of({"switch case"}) if left and s.partner == left.partner
                         and s.start > left.start]
                if after:
                    self.falls[min(after, key=lambda s: s.start)].append(word)
        return self.falls.get(case, [])

    def case(self, word):
        """The `case` that `word`, a `fallthrough`, is in."""
        return self.innermost(s for s in self.of({"switch case"}) if s.surrounds(word))

    def leaves_defer(self, point, entry):
        """Whether a `throw`, `break` or the like before `point` in the
        same `defer` can keep it from running, which isn't counted there."""
        scope = self.scope(point)
        return any(s.start < point and self.scope(s.start) is scope and self.in_defer(s, entry)
                   and any(b.surrounds(s) and b.holds(point) for b in self.of({"defer body"})) and self.skips(s, point)
                   for s in self.of({"leave", "fallthrough"}))

    def is_doubtful(self, statement, is_worked_out, is_calm, point, region, entry):
        """Whether the count of `region`, which holds `point` in
        `statement`, can be wrong for what came before the statement. A
        count above 0 is right to say that the code ran, unless something
        that left was taken off since, or it is worked out from the count of
        the statement (`is_worked_out`)."""
        is_open = region.count in (0, INT64_MAX) or is_worked_out
        # Where nothing leaves the function or its block before it, its block
        # began, so it ran, whatever its count.
        is_whole = is_calm or self.may_be_builder(self.scope(statement.start))
        if is_open and is_whole and self.is_miscounted(statement, entry):
            return True
        # Too low a count that is above 0 is right that the code ran.
        if region.count == 0 and self.follows_break(statement, entry):
            return True
        return any(is_open or self.may_have_left(end, point, region, entry)
                   for end in self.lone_ifs(statement, entry))

    # ---- result builders, which count the code after an `if` with no `else`
    # as if the last block of the `if` ran for the `else` that isn't there

    def lone_ifs(self, statement, entry):
        """Where each `if` with no `else` ends that comes before `statement`
        in its block, one in a loop too, and that a result builder counts
        wrong."""
        block, scope = self.parent(statement), self.scope(statement.start)
        if block is None or not self.is_builder(scope, entry):
            return []
        return [then.end for then in self.lone[scope]
                if then.end <= statement.start and block.surrounds(then)
                and (self.missed(then, entry) is None
                     or self.ended(then, entry, True) != self.missed(then, entry))]

    def is_builder(self, scope, entry):
        """Whether `scope` is a result builder's code. One can hold no
        `return`, `guard`, `repeat`, `defer`, `catch`, `break`, `continue` or
        `fallthrough`, and the count after a statement shows it."""
        if scope not in self.lone:
            followed = {s.partner for s in self.of({"otherwise"})}
            self.lone[scope] = [then for then in self.of({"then"})
                                if then.start not in followed and self.scope(then.start) is scope]
            self.builders[scope] = (
                bool(self.lone[scope]) and self.may_be_builder(scope)
                and any(self.shows_builder(s, entry) for s in self.of({"statement"}) if self.scope(s.start) is scope))
        return self.builders[scope]

    def may_be_builder(self, scope):
        """Whether `scope` holds nothing that no result builder's code can."""
        if scope not in self.allowed:
            barred = self.of({"guard else", "repeat body", "defer body", "catch body", "fallthrough"})
            barred += [s for s in self.of({"leave"}) if s.name != "throw"]
            self.allowed[scope] = scope is not None and all(self.scope(s.start) is not scope for s in barred)
        return self.allowed[scope]

    def shows_builder(self, statement, entry):
        """Whether the count after `statement` is a result builder's: a
        region starts after an `if` with no `else` whose blocks hold nothing
        that changes the count (what leaves, a call that throws or a
        `switch`), or the count is what the builder makes of the blocks of an
        `if` or `switch`, and not what other code does."""
        blocks, is_lone = self.branches(statement)
        following = self.following(statement)
        after = self.after(statement, following, entry) if blocks else None
        if after is not None and is_lone and not any(
                statement.surrounds(s) and self.scope(s.start) is self.scope(statement.start)
                for s in self.of({"leave", "attempt", "throwing loop", "switch case"})):
            return True
        if after is None and following is not None:
            after, _ = self.region_at(following.start, [entry])
        if not blocks or after is None:
            return False
        usual, builders = (self.after_blocks(blocks, is_lone, entry, kind) for kind in (False, True))
        return None not in (usual, builders) and after.count == clamped(builders) != clamped(usual)

    def parent(self, span):
        """The block `span` is right in."""
        if span not in self.parents:
            self.parents[span] = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(span))
        return self.parents[span]

    def branches(self, statement):
        """The blocks of the `if` or `switch` that `statement` ends with, and
        whether it is an `if` with no `else`."""
        if statement in self.blocks:
            return self.blocks[statement]
        around = self.parent(statement)
        scope = self.scope(statement.start)

        def right_in(kind, block):
            return [s for s in self.of({kind}) if statement.start <= s.start and s.end <= statement.end
                    and self.parent(s) is block and self.scope(s.start) is scope]

        found, is_lone = [], False
        for then in right_in("then", around)[-1:]:
            while then is not None:
                found.append(then)
                other = next((s for s in self.of({"otherwise"}) if s.partner == then.start), None)
                is_lone = other is None
                # An `else if` holds the next block itself, not in a statement.
                then = other and next((s for s in right_in("then", other) if not any(
                    other.surrounds(one) and one.start <= s.start and s.end <= one.end
                    for one in self.of({"statement"}))), None)
                if other is not None and then is None:
                    found.append(other)
        cases = right_in("switch case", around)
        if cases and (not found or cases[-1].start > found[-1].end):
            found, is_lone = [s for s in cases if s.partner == cases[-1].partner], False
        self.blocks[statement] = found, is_lone
        return self.blocks[statement]

    def following(self, statement):
        """The statement after `statement` in its block."""
        around = self.parent(statement)
        after = [s for s in self.of({"statement"}) if s.start >= statement.end and self.parent(s) is around]
        return min(after, key=lambda s: s.start, default=None)

    def after(self, statement, following, entry):
        """The region that starts after `statement`: at its end, or in the
        statement `following` it before anything there that starts one, and
        that goes on to the end of their block; None when none does."""
        around = self.parent(statement)
        if following is None:
            return next((r for r in entry.code if statement.end <= r.start < around.end), None)
        last = max((s.end for s in self.of({"statement"}) if self.parent(s) is around), default=statement.end)
        until = min((s.start for s in self.of({"attempt", "then", "guard else", "loop body", "repeat body", "do body",
                                               "switch case"})
                     if s.start >= following.start), default=last)
        return next((r for r in entry.code if statement.end <= r.start <= max(until, following.start)
                     and r.end >= last), None)

    def after_blocks(self, blocks, is_lone, entry, as_builder):
        """The count after a statement with these `blocks`, in a result
        builder or elsewhere; None when one of them can't be told."""
        ended = [self.ended(block, entry, as_builder) for block in blocks]
        if is_lone:
            ended.append(ended[-1] if as_builder else self.missed(blocks[-1], entry))
        return None if None in ended else sum(ended)

    def ended(self, block, entry, as_builder):
        """How often the end of `block` was reached, by the compiler's count,
        in a result builder or elsewhere; None when that can't be told."""
        if block.flag:
            return 0
        inside = [s for s in self.of({"statement"}) if self.parent(s) is block]
        last = max(inside, key=lambda s: s.start, default=None)
        blocks, is_lone = self.branches(last) if last else ([], False)
        if blocks and not any(last.end <= r.start < block.end for r in entry.code):
            return self.after_blocks(blocks, is_lone, entry, as_builder)
        region, _ = self.region_at((block.end[0], block.end[1] - 1), [entry])
        return None if region is None or region.count >= INT64_MAX else region.count

    def missed(self, then, entry):
        """How often the condition of the block `then` was read and not met,
        by the compiler's count; None when that can't be told."""
        around = [s for s in self.of({"otherwise", "statement"}) if s.end == then.end and s.surrounds(then)]
        whole = max(around, key=lambda s: (s.start, s.kind), default=None)  # from its `if` on
        if whole is None:
            return None
        before, _ = self.region_at((then.start[0], then.start[1] - 1), [entry])
        if before is None or before.start <= whole.start:
            # The first condition has a region, but for one that binds.
            first = (whole.start[0], whole.start[1] + len("if "))
            read = next((r for r in entry.code if r.start == first), None)
            if read is None and (whole.kind == "otherwise" or before is None or before.start == whole.start):
                return None
            before = read or before
        begun, _ = self.region_at(then.start, [entry])
        if before is None or begun is None or INT64_MAX in (before.count, begun.count):
            return None
        return before.count - begun.count

    def may_have_left(self, since, point, region, entry):
        """Whether something from `since` on, before `point`, can keep the
        code there from running, which is taken off its count, unless the
        counts show that a `try` threw nothing."""
        scope = self.scope(point)
        left = [*self.leaving(), *self.of({"fallthrough"}), *(s for s in self.of({"attempt"}) if s.name == "?")]
        return any(since <= s.start and self.scope(s.start) is scope
                   and (s.end <= point or (s.start < region.start and s.holds(point)))
                   and (s.holds(point) if s.name == "?" else self.skips(s, point))
                   and not (s.kind == "attempt" and s.end <= point and self.threw_nothing(s, entry)) for s in left)

    def threw_nothing(self, attempt, entry):
        """Whether the code after `attempt`, a `try`, has a region that ran as
        often as that before it."""
        before, _ = self.region_at(attempt.start, [entry])
        after, _ = self.region_at(attempt.end, [entry])
        return (before is not None and after is not None and after.start > attempt.start
                and before.count == after.count < INT64_MAX)

    def skips_condition(self, start):
        """Whether the `repeat` body at `start` can be left without coming
        to its condition, which the compiler counts with it."""
        body = next(s for s in self.of({"repeat body"}) if s.start == start)
        for leave in self.leaving():
            if body.surrounds(leave) and self.scope(leave.start) is self.scope(start):
                loop = self.innermost(s for s in self.of({"loop body", "repeat body"}) if s.surrounds(leave))
                if leave.name == "continue" and leave.label is None and loop is body:
                    continue
                if leave.name not in ("break", "continue") or self.breaks_out(leave, body):
                    return True
        return False

    # ---- counts that can't be right

    def leaving(self):
        """The spans that can leave the block they are in: `return` and the
        like, and what can throw."""
        return self.of({"leave", "throwing loop"}) + [s for s in self.of({"attempt"}) if s.name == ""]

    def is_calm(self, scope):
        """Whether `scope` is a function or closure that nothing can leave
        early. A `break` or `continue` only leaves a block in it."""
        if scope not in self.calm:
            self.calm[scope] = scope.kind in ("body", "closure") and not any(
                self.scope(s.start) is scope and self.is_early(s, scope) for s in self.leaving())
        return self.calm[scope]

    def is_early(self, leave, scope):
        """Whether what can leave `scope` there can skip a statement of it. A
        `return` can't when nothing comes after the statement it is in, nor
        after those that one is in."""
        if leave.name in ("break", "continue"):
            return False
        if leave.name != "return":
            return True
        block = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(leave))
        while block is not None and block is not scope:
            if block.kind in ("loop body", "repeat body", "defer body"):
                return True
            around = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(block))
            own = self.innermost(s for s in self.of({"statement"}) if s.surrounds(block) and around.surrounds(s))
            if own is None or any(s.start >= own.end and around.surrounds(s) for s in self.of({"statement"})):
                return True
            block = around
        return False

    def breaks_out(self, leave, block):
        """Whether a `break` or `continue` leaves `block`, which it is in: a
        loop or `case` in the block isn't what it leaves."""
        left = self.left(leave)
        return left is None or not block.surrounds(left)

    def left(self, leave):
        """What a `break` or `continue` leaves: the loop's block or `case`
        it is in, or the statement whose label it has."""
        if leave.label is not None:
            return self.innermost(s for s in self.of({"labelled statement"})
                                  if s.label == leave.label and s.surrounds(leave))
        kinds = {"loop body", "repeat body"} | ({"switch case"} if leave.name == "break" else set())
        return self.innermost(s for s in self.of(kinds) if s.surrounds(leave))

    def skips(self, leave, point):
        """Whether what leaves there can keep the code at `point`, which
        comes after it, from running: a `break` can't when it leaves a loop
        the point isn't in, a `fallthrough` when its `case` doesn't hold the
        point, nor an error that a `do` before it catches."""
        if leave.kind == "fallthrough":
            left = self.innermost(s for s in self.of({"switch case"}) if s.surrounds(leave))
            return left is None or left.holds(point)
        if leave.name in ("break", "continue"):
            left = self.left(leave)
            return left is None or left.holds(point)
        if leave.name == "return":
            return True
        scope = self.scope(leave.start)
        around = [s for s in self.of({"attempt", "do body"}) if s.surrounds(leave) and self.scope(s.start) is scope]
        for span in sorted(around, key=Span.order, reverse=True):
            if span.kind == "attempt" and span.name != "":
                return span.name != "!" and span.holds(point)
            if span.kind == "do body":
                if span.holds(point):
                    return True
                if any(s.start == span.partner and s.flag for s in self.of({"do statement"})):
                    return any(self.skips(s, point) for s in self.caught_words(span.partner))
        return True

    def caught_words(self, start):
        """What can leave the `catch` blocks of the `do` at `start`."""
        bodies = [s for s in self.of({"catch body"}) if s.partner == start]
        scope = self.scope(start)
        return [s for s in [*self.leaving(), *self.of({"fallthrough"})]
                if self.scope(s.start) is scope and any(b.surrounds(s) for b in bodies)]

    def last_word(self, block):
        """The word that ends `block`, whose last statement leaves it."""
        words = [s for s in self.of({"leave"}) if block.surrounds(s) and self.scope(s.start) is self.scope(block.start)]
        return max(words, key=lambda s: s.start, default=None) if block.flag else None

    def is_closed(self, block, point):
        """Whether nothing goes on after `block` to the code at `point`, as
        its last statement leaves it: the count of that code is right then,
        whatever an error in the block skipped."""
        word = self.last_word(block)
        return word is not None and (word.name in ("return", "throw") or self.skips(word, point))

    def strays(self, start, block, point):
        """What the `break`s and `continue`s from `start` on in `block`
        leave without coming to `point`: the compiler counts the code after
        by how often they ran, which it can get wrong. One in code with a
        counter of its own is counted right."""
        found = []
        for word in self.of({"leave"}):
            if (word.name in ("break", "continue") and block.surrounds(word) and start <= word.start
                    and self.scope(word.start) is self.scope(block.start) and not self.skips(word, point)):
                around = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(word))
                while around is not block and around.kind in ("do body", "otherwise"):
                    around = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(around))
                if around is block:
                    found.append(self.left(word))
        return found

    def is_miscounted(self, statement, entry):
        """Whether a statement has another count than its block's start,
        though nothing before it in the block can leave that. In a result
        builder, the code after an `if` with no `else` gets twice the count
        of the `if`'s body, and what an `if` that throws holds is taken off
        the code before it; and in any function, a `break` is taken off the
        code after a `repeat`."""
        block = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(statement))
        scope = self.scope(statement.start)
        if block is None or any(block.surrounds(s) and s.start < statement.start and self.scope(s.start) is scope
                                and self.skips(s, statement.start) for s in [*self.leaving(), *self.of({"fallthrough"})]):
            return False
        own, _ = self.region_at(statement.start, [entry])
        begun, _ = self.region_at(block.start, [entry])
        return own is not None and begun is not None and own.count != begun.count

    def follows_break(self, statement, entry):
        """Whether a `break` or `continue` of a `repeat` before `statement`
        in its block ran: the compiler takes each off the code after."""
        block = self.innermost(b for b in self.of(BLOCKS) if b.surrounds(statement))
        before = [b for b in self.of({"repeat body"}) if block is not None and block.surrounds(b)
                  and b.end <= statement.start and self.scope(b.start) is self.scope(statement.start)]
        return any(leave.name in ("break", "continue") and body.surrounds(leave) and self.is_own(leave, body)
                   and self.has_run(leave, body, entry) for body in before for leave in self.of({"leave"}))

    def is_own(self, leave, body):
        """Whether a `break` or `continue` is of the `repeat` whose braces are
        `body`: it names that by no label, or by its own."""
        left = self.left(leave)
        return left is body or (left is not None and left.kind == "labelled statement" and left.surrounds(body)
                                and not left.surrounds(self.parent(body)))

    def has_run(self, leave, around, entry):
        """Whether the code of `leave` ran, in the scope of `around`."""
        region, _ = self.region_at(leave.start, [entry])
        return region is not None and region.count > 0 and self.scope(leave.start) is self.scope(around.start)

    # ---- errors the compiler doesn't count

    def errors(self, entry):
        """(span, places): what can throw in `entry` without a call that
        does, and each place it can throw at. The compiler starts a region
        after a call that can throw, taking the errors off its count, but
        none after a getter, an `async let` or a `for try await`. The `try`
        of an autoclosure's code can be outside it."""
        if entry in self.uncounted:
            return self.uncounted[entry]
        found = self.uncounted[entry] = []
        for span in self.of({"attempt", "throwing loop"}):
            if span.end <= entry.start or entry.end <= span.start:
                continue
            if span.kind == "throwing loop":
                found.append((span, [span.end]))
            elif span.name != "!":
                read = [s for s in self.under({"member", "name", "call", "called", "operator"}, span)
                        if entry.start <= s.start and s.end <= entry.end]
                places = [s.end for s in read if self.can_throw(s)]
                if span.name == "async" and not self.in_defer(span, entry):
                    pass  # no `try` says that anything there throws
                elif not self.is_counted(span, entry):
                    kinds = {"member", "call", "operator"} if self.in_defer(span, entry) else {"member"}
                    places += ([s.end for s in read if s.kind in kinds and s.name not in STANDARD_OPERATORS]
                               or [s.end for s in read if s.kind == "name" and not self.is_local(s)])
                found.append((span, places))
        return found

    def can_throw(self, read):
        """Whether what is read there is taken to throw, whatever is called
        beside it: a property with the name of one the package declares with
        `get throws`, a task's awaited `value`, or an awaited `async let`. A
        bare name can be a local variable's or parameter's, which hides the
        property, or a global's, after whose getter the compiler does start
        a region, as after a call. What is called at once can be a function
        of that name: a region after the call shows that it is, unless the
        property gives a closure that can throw as well."""
        is_awaited = any(s.start <= read.start and read.end <= s.end for s in self.of({"awaited"}))
        if read.kind == "member":
            return read.name in self.getters.names or (read.name == "value" and is_awaited)
        if read.kind not in ("name", "called"):
            return False
        meant = None if read.kind == "called" and read.flag else self.binding(read)
        if meant is not None:
            return is_awaited and meant.kind == "async let"
        if read.name not in self.getters.names or self.has_region(read.end):
            return False
        return not self.has_region(read.partner) or (read.kind == "called" and self.getters.gives(read))

    def has_region(self, start):
        """Whether a region starts at `start`."""
        return any(region.start == start for entry in self.entries for region in entry.code)

    def is_local(self, read):
        """Whether the bare name `read` is a local variable or parameter,
        which can't throw but for a getter of its own, and that is counted."""
        meant = self.binding(read)
        return meant is not None and meant.kind == "local name"

    def binding(self, read):
        """The span of what binds the bare name `read` in a function or
        closure, the nearest one; None when none does. A type in a function
        can't read what the function binds, so its own properties count."""
        types = [s for s in self.of({"type body"}) if s.holds(read.start)]
        return self.innermost(s for s in self.of({"local name", "async let"})
                              if s.name == read.name and s.holds(read.start)
                              and all(body.holds(s.start) for body in types))

    def in_defer(self, span, entry):
        """Whether `entry` counts `span` in a `defer` it holds: no region
        starts there. An autoclosure in a `defer` has regions of its own."""
        scope = self.scope(span.start)
        return any(s.surrounds(span) and entry.start <= s.start and self.scope(s.start) is scope
                   for s in self.of({"defer body"}))

    def under(self, kinds, attempt):
        """The spans of `kinds` under `attempt` itself: those in a closure or
        under a `try` in it aren't."""
        nested = [s for s in self.of({"attempt"}) if attempt.surrounds(s) and not s.surrounds(attempt)]
        scope = self.scope(attempt.start)
        return [s for s in self.of(kinds) if attempt.start <= s.start and s.end <= attempt.end
                and self.scope(s.start) is scope and not any(n.surrounds(s) for n in nested)]

    def is_counted(self, attempt, entry):
        """Whether a call under `attempt` itself throws: a region starts
        after it, or would, but for the end of the region it is in, which
        leaves it empty and out of the export. None starts after a call that
        ends a `return`, `throw` or `try?`, whether it throws or not: it is
        taken to. One in an autoclosure under the `try` counts for all of it,
        unless `entry` is an autoclosure too, no region starts in it, and one
        starts right after it: then it threw, and the operator or function
        it was given to threw that on."""
        if self.in_defer(attempt, entry):
            return False
        nested = [s for s in self.of({"attempt"}) if attempt.surrounds(s)]

        def starts(entries):
            return {r.start for e in entries for r in e.code
                    if attempt.start < r.start <= attempt.end and r.start not in self.starts
                    and not any(n.start < r.start <= n.end for n in nested)}

        if starts([entry]):
            return True
        scope = self.scope(attempt.start)
        within = [e for e in self.entries if e.start < attempt.end and attempt.start < e.end and e is not entry
                  and self.scope(e.start) is scope]
        others = starts(within) - {e.start for e in within}
        if attempt.start < entry.start and entry.end in others:
            return False
        if others:
            return True
        last = {r.end for e in [entry, *within] for r in e.code} | {s.end for s in self.of({"leave"})}
        if attempt.name in ("?", "async"):
            last.add(attempt.end)
        return any(call.end in last for call in self.under({"call"}, attempt))

    def error_skips(self, error, stretches, point, region, entry):
        """Whether an error thrown in one of `stretches` can skip the code
        at `point`, whose region counts it all the same."""
        thrower, places = error
        scope = self.scope(thrower.start)
        if scope is not self.scope(point):
            return False  # an error in a closure leaves the closure, and its call throws it on
        # One in the other side of the same `if` or `?:` can't.
        firsts = {s.start: s.end for s in self.of({"then", "ternary then"})}

        def is_before(place, since, end):
            others = [(s.partner, firsts[s.partner]) for s in self.of(WORKED_OUT) if s.holds(end)]
            return since <= place <= end and not any(start < place <= last for start, last in others)

        if not any(is_before(place, *stretch) for place in places for stretch in stretches):
            return False
        if thrower.name in ("?", "async"):
            return thrower.holds(point)
        return self.goes_on(thrower, None, [], point, region, entry)

    def goes_on(self, source, whole, strays, point, region, entry):
        """Whether the code at `point` is counted though the error of
        `source` skipped it. `whole` is the `do` statement that caught it, if
        one did, and `source` then: it goes on after that, but the compiler
        counts it twice. `strays` are the statements it can leave by a
        `break` or `continue` that is counted wrong."""
        scope = self.scope(source.start)
        around = [s for s in self.spans if s.surrounds(source) and self.scope(s.start) is scope]
        for span in sorted(around, key=Span.order, reverse=True):
            if whole is None and span.kind == "attempt" and span.name != "":
                # `try?` goes on after it, an `async let` throws where it is awaited, `try!` ends the process
                return span.name != "!" and span.holds(point)
            if span.holds(point):
                if whole is not None:
                    break
                if span.kind == "do body":
                    return True
                continue
            if span.kind == "defer body":
                return False
            if span.kind in BLOCKS:
                begun = self.innermost(s for s in self.of({"statement"}) if s.holds(source.start) and span.surrounds(s)
                                       and self.innermost(b for b in self.of(BLOCKS) if b.surrounds(s)) is span)
                strays = strays + self.strays(begun.start if begun else source.start, span, point)
                if self.is_closed(span, point):
                    return any(self.is_less(stray, point, region) for stray in strays)
            if span.kind == "do body" and whole is None:
                caught = next((s for s in self.of({"do statement"}) if s.start == span.partner), None)
                if caught is not None and self.catch_skips(caught, strays, point, region, entry):
                    return True
                if caught is not None and caught.flag:
                    return False
        return whole is None or (not self.in_defer(whole, entry)
                                 and any(self.is_less(one, point, region) for one in [whole, *strays]))

    def catch_skips(self, whole, strays, point, region, entry):
        """The same when the `do` statement `whole` catches the error."""
        if all(self.is_unrun(s) for s in self.of({"catch body"}) if s.partner == whole.start):
            return False  # nothing was caught
        return (any(self.skips(s, point) for s in self.caught_words(whole.start))
                or self.goes_on(whole, whole, strays, point, region, entry))

    def is_less(self, whole, point, region):
        """Whether something is taken off the count after `whole`, which is
        too high, so that it can be above 0 at `point` though nothing came
        there: what left after it, or in it, or in a loop that comes to it
        again, a call that threw under the `try` around `point`, after which
        its region starts, or an `if`'s body, from which its `else` is worked
        out."""
        scope = self.scope(whole.start)
        loops = [s for s in self.of({"loop body", "repeat body"})
                 if s.surrounds(whole) and self.scope(s.start) is scope and not s.holds(point)]
        loops += [whole] if whole.kind != "do statement" else []
        left = [s for s in [*self.leaving(), *self.of({"fallthrough"})]
                if self.scope(s.start) is scope and self.skips(s, point)]
        if any(loop.surrounds(s) for loop in loops for s in left):
            return True
        return region.start != whole.end and (
            any(whole.end <= s.start and s.end <= point for s in left)
            or any(whole.end <= s.start < region.start and s.name != "!" and s.holds(point)
                   for s in self.of({"attempt"}))
            or any(whole.end <= s.start and s.holds(point) for s in self.of(WORKED_OUT)))

    def is_unrun(self, body):
        """Whether a region of its own says that `body` didn't run."""
        region, _ = self.region_at(body.start, self.entries)
        return region is not None and region.start == body.start and region.count == 0

    # ---- the figures

    def lines(self, counted):
        """The scan's `markers`: for each rule on a mapped line whose count
        doesn't say of all its marks that they ran, or that none did, how
        many there are of each verdict. `counted` is the file's line data."""
        by_line = defaultdict(list)
        for mark in self.of({"mark"}):
            if mark.partner[0] in counted:  # SwiftProjectLint gives the line the expression starts on
                by_line[(mark.partner[0], mark.name)].append(self.verdict(mark.start))
        out = []
        for (line, rule), verdicts in sorted(by_line.items()):
            count, partly = counted[line]
            if not partly and set(verdicts) == {"ran" if count > 0 else "unrun"}:
                continue
            out.append({"line": line, "rule": rule, "total": len(verdicts),
                        **{name: verdicts.count(name) for name in ("uncounted", "unrun", "unsure")}})
        return out

    def runs_on_use(self, entry, record, only_calls):
        """Whether PRD §7.8 counts `entry`, which is attached to the type
        `record`, among what using an instance runs and building one
        doesn't: it is a lazy property's getter, or a closure that nothing
        called or that the type keeps. An autoclosure is neither, and nor is
        a closure in one that the type keeps, which no list there names.
        `only_calls` says whether the type's initialiser can only call a
        closure it is given."""
        if AUTOCLOSURE.search(entry.name):
            return False
        if not CLOSURE.search(entry.name):
            return any(s.flag and (s.start, s.end) == (entry.start, entry.end) for s in self.of({"initial value"}))
        if entry.code[0].count == 0:
            return True
        own = self.innermost(s for s in self.of({"closure"}) if s.start <= entry.start and entry.end <= s.end)
        return own is not None and self.is_kept(own, record, only_calls)

    def is_kept(self, closure, record, only_calls):
        """Whether the type `record` keeps a closure in an initial value: it
        is the whole value, or an argument of the type's own initialiser,
        unless that can only call it (`only_calls`)."""
        value = self.innermost(s for s in self.of({"initial value"}) if s.surrounds(closure))
        if value is None:
            return False
        if closure.flag and self.outer[closure] is value:
            return True
        if closure.name is None:
            return False
        name = plain_names(record["name"])
        made = plain_names(closure.name).removesuffix(".init")
        if closure.name == ".init":
            # It makes what the property's type says when it is the whole
            # value; in an argument or a list, the source doesn't say what.
            call = self.innermost(s for s in self.of({"call"}) if s.surrounds(closure))
            if call is None or (call.start, call.end) != (value.start, value.end):
                return False
            made = plain_names((value.name or "").strip("()?! "))
        is_own = made in ("Self", name, f"{record['module']}.{name}") or (made and name.endswith("." + made))
        return bool(is_own) and not only_calls(closure)


class Getters:
    """The properties the package declares with `get throws`, as the file
    `path` sees them."""

    def __init__(self, spans, path, types=None):
        self.path = path
        self.types = types
        self.named = defaultdict(list)
        for file, per_file in spans.items():
            for span in per_file:
                if span.kind == "throwing getter":
                    self.named[span.name].append((file, span))
        self.names = set(self.named)
        self.local = [s for s in spans[path] if s.kind == "function" and s.flag]

    def gives(self, call):
        """Whether what `call` calls can be a closure that such a property
        gives and that can throw itself, not a function of its name. It is a
        function when no such closure takes the call's arguments, or when a
        function around it, or the type it is in, declares one of that name
        and no such property."""
        if not any(self.types is None or self.types.can_throw(file, getter, getter.label, call)
                   for file, getter in self.named[call.name]):
            return False
        if call.flag and call.label not in ("self", "Self"):
            return True  # of what, the source doesn't say
        if not call.flag and any(s.name == call.name and s.holds(call.start) and takes(s.arguments, call.arguments)
                                 for s in self.local):
            return False
        return self.types is None or not self.types.is_function(call, self.path)


def takes(parameters, arguments):
    """Whether a function with these `parameters`, each its label with a `=`
    when it may be left out and a `*` when it takes any number, then a `/` and
    its type, takes a call's `arguments`, given by their labels: nothing for a
    first trailing closure. Each goes to the first parameter left that can
    take it, and none that needs one may be passed over."""
    left = [(*head_and_type(parameter), "=" in parameter) for parameter in parameters]
    last = None  # the parameter that took the argument before
    for index, argument in enumerate(arguments):
        if argument == "_" and last is not None and last.endswith("*"):
            continue
        while True:
            if not left:
                return False
            last, written, is_optional = left.pop(0)
            if argument:
                if last.rstrip("=*") == argument:
                    break
            elif written != "plain" and written_path(written).split(".")[-1] not in NO_FUNCTIONS:
                # A closure leaves an optional one out for a later one that
                # is needed before the next trailing closure's.
                after = arguments[index + 1] if index + 1 < len(arguments) else None
                between = itertools.takewhile(lambda one: one[0].rstrip("=*") != after, left)
                if not (is_optional and any(not one[2] for one in between)):
                    break
            if not is_optional:
                return False
    return all(is_optional for _, _, is_optional in left)


def head_and_type(parameter):
    """A function's parameter's label, with its signs, and its type."""
    head, _, written = parameter.partition("/")
    return head, written


class TypeNames:
    """What the names of types mean in the package's sources, for which
    initialiser a call can mean and what that can do with a closure. A type
    is known by where it can be used, a file or a target, and its path; one of
    another package, which an extension here can add to, has None for the
    place."""

    def __init__(self, package, spans, type_at, runs):
        self.package = package
        self.type_at = type_at
        self.runs = runs
        self.targets = {file["path"]: file["module"] for file in package.scan["files"]}
        self.imports = defaultdict(set)  # file -> the package's targets it imports
        self.whole = defaultdict(set)  # file -> those it doesn't import a single declaration of
        self.single = defaultdict(set)  # (file, name) -> those it imports that declaration of
        self.testable = defaultdict(set)  # file -> the targets whose internal names it sees too (`@testable`)
        self.passed_on = passed_on = defaultdict(set)  # target -> those whose importers get its names (`@_exported`)
        by_name = {module: target for target, module in package.modules.items()}
        for path, per_file in spans.items():
            for span in per_file:
                if span.kind == "import" and span.name in by_name:
                    self.imports[path].add(by_name[span.name])
                    found = self.single[(path, span.label)] if span.label else self.whole[path]
                    found.add(by_name[span.name])
                    if "testable" in span.modifiers:
                        self.testable[path].add(by_name[span.name])
                    if span.flag:
                        passed_on[self.targets[path]].add(by_name[span.name])
        for found in (*self.imports.values(), *self.whole.values()):
            waiting = list(found)
            while waiting:
                more = passed_on[waiting.pop()] - found
                found |= more
                waiting += more
        self.reach = defaultdict(set)  # target -> the targets any file of it imports
        for path, found in self.imports.items():
            self.reach[self.targets[path]] |= found
        self.types = set()  # (place, path) of the types declared in the package
        self.aliases = defaultdict(list)  # (place, path of the type around it, name) -> [(file, span)]
        self.local_aliases = defaultdict(list)  # file -> spans
        self.classes = {}  # type -> (file, span)
        self.initialisers = defaultdict(list)  # type -> [(file, span, parameters)] of those that were compiled
        self.properties = defaultdict(list)  # struct -> [(file, span)] of what the initialiser Swift makes for it sets
        self.functions = defaultdict(list)  # type, or (target, ()) for none -> its functions' spans
        # The types with a function that a call of their value calls and that can throw. A type can have it from
        # another, so any the package declares might have one.
        self.callable = set()
        self.protocols = set()
        self.getters = defaultdict(set)  # the same for its properties with `get throws`
        self.with_own = set()  # the types with an initialiser in their own braces, for which Swift makes none
        self.above = {}  # class -> the type it inherits
        self.read(spans)

    def read(self, spans):
        """Collects the declarations. The types come first, and the aliases
        of a file or target, which an extension can be written with."""
        records = [record for per_file in self.package.types_by_file.values() for record in per_file]
        extensions = [record for record in records if record["kind"] == "extension"]
        for record in records:
            if record["kind"] != "extension":
                self.types.add((self.place(record), self.path(record)))
            if record["kind"] == "protocol":
                self.protocols.add((self.place(record), self.path(record)))
        members = []
        for path, per_file in spans.items():
            for span in per_file:
                if span.kind == "local alias":
                    self.local_aliases[path].append(span)
                elif span.kind == "type alias":
                    record = self.type_at(path, span.start)
                    if record is None:
                        self.aliases[(self.targets[path], (), span.label)].append((path, span))
                    else:
                        members.append((path, span, record))
        for record in extensions:  # a type declared in one is that type's
            start, end = record_range(record)
            for inner in sorted(self.package.types_by_file[record["file"]], key=record_range):
                if start < record_range(inner)[0] < end:
                    self.types.add(self.home(inner))
        for path, span, record in members:
            self.aliases[(*self.home(record), span.label)].append((path, span))
        for path, per_file in spans.items():
            parameters = defaultdict(list)
            for span in per_file:
                if span.kind == "parameter":
                    parameters[span.partner].append(span)
            for span in per_file:
                known = span.kind in ("class", "initialiser", "stored property")
                record = self.type_at(path, self.inside(span)) if known else None
                if span.kind == "throwing getter" or (span.kind == "function" and not span.flag):
                    around = self.type_at(path, span.start)
                    home = self.home(around) if around else (self.targets[path], ())
                    if span.kind == "function":
                        self.functions[home].append(span)
                        if span.name == "callAsFunction" and "throws" in span.modifiers:
                            self.callable.add(home)
                    else:
                        self.getters[home].add(span.name)
                if record is None:
                    continue
                if span.kind == "class":
                    self.classes[self.home(record)] = path, span
                elif span.kind == "stored property":
                    if record["kind"] == "struct":
                        self.properties[self.home(record)].append((path, span))
                elif not (span.flag and self.runs(path, span) is None):
                    self.initialisers[self.home(record)].append((path, span, parameters[span.start]))
                    if record["kind"] != "extension":
                        self.with_own.add(self.home(record))

    def is_function(self, call, path):
        """Whether `call`, of a bare name or of a member of `self`, calls a
        function: the nearest type around it, or superclass of that, that
        declares the name for something the call fits has it for one."""
        around = self.around(path, call.start)
        for home in around[:1] if call.flag else [*around, (self.targets[path], ())]:
            tried = []
            while home is not None and home not in tried:
                if call.name in self.getters[home]:
                    return False
                if any(s.name == call.name and takes(s.arguments, call.arguments) for s in self.functions[home]):
                    return True
                tried.append(home)
                home = self.superclass(home) if home in self.classes else None
        return False

    def can_throw(self, path, span, name, call, tried=()):
        """Whether calling a value of the type `name`, with which `span` is
        written in the file `path`, as `call` does can throw. Of a type that
        nothing is known of, it is taken to when some type's can."""
        # Values of these can only be called when another package's types, or
        # a protocol's, which may be theirs, are given the function.
        of_others = not self.callable <= self.types - self.protocols
        if {"optional", "plain"} & set(span.modifiers):
            return of_others
        if "function" in span.modifiers:
            return ("throws" in span.modifiers and set(call.arguments) <= {"_", ""}
                    and span.count in (None, len(call.arguments)))
        if name is None or span in tried or "generic" in span.modifiers:
            return bool(self.callable)
        found = self.meaning(path, span, name=name)
        if found is None and written_path(name).split(".")[-1] in NO_FUNCTIONS:
            return of_others
        if found is None or found[0] != "alias":
            return bool(self.callable)
        return any(self.can_throw(file, alias, alias.name, call, (*tried, span)) for file, alias in found[1])

    def around(self, path, point):
        """The types and extensions around `point`, from the innermost: an
        extension `A.B` is in `B` alone."""
        holding = [record for record in self.package.types_by_file[path]
                   if record_range(record)[0] <= point <= record_range(record)[1]]
        return [self.home(record) for record in sorted(holding, key=record_range, reverse=True)]

    @staticmethod
    def inside(span):
        """A place whose innermost type is the one `span` belongs to: for a
        class, its `}`."""
        return (span.end[0], span.end[1] - 1) if span.kind == "class" else span.start

    @staticmethod
    def path(record):
        """The names of `record`'s type, from the outermost."""
        return tuple(written_path(record["name"].partition(" where ")[0]).split("."))

    def place(self, record):
        """Where `record`'s type can be used: its file when it is private
        there, else its target. One in a function has a place no name
        outside it leads to."""
        if record.get("isLocal"):
            return record["file"] + " (local)"
        is_file_scoped = self.package.type_owner(record).endswith(" @ " + record["file"])
        return record["file"] if is_file_scoped else record["module"]

    def home(self, record):
        """The type `record` declares or adds to."""
        path, place = self.path(record), self.place(record)
        if record["kind"] != "extension" and (record.get("isLocal") or (place, path[:1]) in self.types):
            return place, path
        file = record["file"]
        first = self.top(path[0], file)
        found = self.follow(first, path[1:], file, (), True)
        if found is None and first is not None:
            # A type the extension it is in declares, which isn't known yet.
            found, path = self.follow(first, path[1:-1], file, (), True), path[-1:]
            if found and found[0] == "type":
                return found[1][0], found[1][1] + path
        return found[1] if found and found[0] == "type" else (None, self.path(record))

    def can_see(self, file, span, viewer):
        """Whether the file `viewer` can use what `span` declares in `file`."""
        if {"private", "fileprivate"} & set(span.modifiers):
            return file == viewer
        target, own = self.targets[file], self.targets[viewer]
        return (target == own or (target in self.reach[own] and self.is_shared(span))
                or target in self.testable[viewer])

    @staticmethod
    def is_shared(span):
        """Whether another target can use what `span` declares."""
        return bool({"public", "open", "package"} & set(span.modifiers))

    # What a name means is ("alias", [(file, span)]), ("type", type),
    # ("module", target) or None.

    def top(self, name, file):
        """What `name` means outside every type and function: what `file` or
        its target declares hides what it imports, and that a module. An
        import of that name alone says which it is; else aliases of several
        imported targets are all given."""
        for place in (file, self.targets[file]):
            found = self.member((place, ()), name, file)
            if found is not None:
                return found
        for places in (self.single.get((file, name), ()), self.whole[file], self.imports[file]):
            imported = [self.member((place, ()), name, file) for place in sorted(places)]
            imported = [found for found in imported if found is not None]
            if imported and all(kind == "alias" for kind, _ in imported):
                return "alias", [alias for _, aliases in imported for alias in aliases]
            if imported:
                return next(found for found in imported if found[0] != "alias")
        return next((("module", target) for target in sorted({self.targets[file]} | self.imports[file])
                     if self.package.modules[target] == name), None)

    def member(self, around, name, file, tried=()):
        """What `name` means in the type `around`, or in a superclass."""
        place, path = around
        aliases = [(f, s) for f, s in self.aliases[(place, path, name)] if self.can_see(f, s, file)]
        if aliases:
            return "alias", aliases
        if (place, (*path, name)) in self.types:
            return "type", (place, (*path, name))
        above = self.superclass(around) if around in self.classes and around not in tried else None
        return self.member(above, name, file, (*tried, around)) if above else None

    def follow(self, found, names, file, tried, is_type=False):
        """What the path `names` leads to from `found`, going on from the
        type an alias stands for; with `is_type`, at its end too."""
        for index in range(len(names) + 1):
            if found is not None and found[0] == "alias" and (is_type or index < len(names)):
                path, span = found[1][0]
                if span in tried or span.name is None:
                    return None
                tried = (*tried, span)
                found = self.meaning(path, span, tried, True)
            if found is None or index == len(names):
                break
            if found[0] == "module":
                # What a module re-exports can be named by it, too.
                reached, waiting = [], [found[1]]
                while waiting:
                    reached.append(waiting.pop(0))
                    waiting += sorted(self.passed_on[reached[-1]] - {*reached, *waiting})
                known = (self.member((place, ()), names[index], file) for place in reached)
                found = next((one for one in known if one is not None), None)
            else:
                found = self.member(found[1], names[index], file)
        return found

    def meaning(self, path, span, tried=(), is_type=False, name=None):
        """What the type that `span`, in the file `path`, is written with
        means there, or `name`, one of the types it is written with: the
        nearest declaration with that name counts."""
        names = written_path(name or span.name).split(".")
        around = self.around(path, self.inside(span))
        if span.kind == "class":  # its superclass is a name around it, not in it
            around = around[1:]
        found = ("type", around[0]) if names[0] == "Self" and around else None
        for home in around:
            found = found or self.member(home, names[0], path)
        local = [s for s in self.local_aliases[path] if s.label == names[0] and s is not span and s.holds(span.start)]
        if found is None and local:
            found = "alias", [(path, max(local, key=Span.order))]
        return self.follow(found or self.top(names[0], path), names[1:], path, tried, is_type)

    def superclass(self, known):
        """The class of the package the class `known` inherits, if any."""
        found = self.inherited(known)
        return found if found in self.classes else None

    def inherited(self, known):
        """The first type the class `known` inherits, a class or protocol of
        the package; None when it is no such type."""
        if known not in self.above:
            self.above[known] = None  # for a class that would inherit itself
            found = self.composed(*self.classes[known])
            self.above[known] = next((one for one in found if one in self.classes), next(iter(found), None))
        return self.above[known]

    def composed(self, path, span, tried=()):
        """The types that `span` is written with: more than one for `A & B`,
        or for an alias of that."""
        found = []
        for name in (span.name or "").split("&") if span not in tried else ():
            meant = self.meaning(path, span, (*tried, span), name=name.strip()) if name.strip() else None
            if meant is not None and meant[0] == "alias":
                found += self.composed(*meant[1][0], (*tried, span))
            elif meant is not None and meant[0] == "type":
                found.append(meant[1])
        return found

    def only_calls(self, path, span, tried=()):
        """Whether the type of a parameter, or of an alias, is a function's
        that isn't `@escaping`. Of an alias declared twice in a target, in
        the branches of an `#if`, one is enough, but each target must have
        one: a file that imports the name from two means one of them."""
        if span.flag or span.name is None or span in tried or "kept" in span.modifiers:
            return span.flag
        found = self.meaning(path, span)
        if found is None or found[0] != "alias":
            return False
        by_target = defaultdict(list)
        for file, alias in found[1]:
            by_target[self.targets[file]].append((file, alias))
        return all(any(self.only_calls(file, alias, (*tried, span)) for file, alias in aliases)
                   for aliases in by_target.values())

    def takes_closure(self, path, span, tried=()):
        """Whether the type of a parameter, or of an alias, is a function's,
        kept or not, or an optional one's; None when nothing says, as for a
        generic type or one another package declares."""
        if "function" in span.modifiers or "escaping" in span.modifiers:
            return True
        if "generic" in span.modifiers:
            return None
        if span.name is None or span in tried:
            return False
        if written_path(span.name) in NO_FUNCTIONS or "&" in span.name:
            return False
        found = self.meaning(path, span)
        if found is None or found[0] != "alias":
            return None if found is None else False
        answers = [self.takes_closure(file, alias, (*tried, span)) for file, alias in found[1]]
        return True if True in answers else None if None in answers else False

    def made_by(self, known, closure, viewer, tried=()):
        """The initialisers of the type `known` that a call in the file
        `viewer` that gives `closure` can mean: its own and those it
        inherits, but for any with the labels of one of its own that the
        call can mean and that overrides one. One that
        never ran isn't meant. A class with no designated initialiser of its
        own inherits its superclass's, and one that overrides all of those
        the convenience ones."""
        own = self.initialisers[known]
        found = [one for one in own if self.can_see(one[0], one[1], viewer) and self.runs(one[0], one[1]) != 0
                 and self.given(closure, one[0], one[2])]
        if known not in self.classes or known in tried:
            return found
        above = self.superclass(known)
        if above is None:
            return found
        home = self.classes[known][0]
        needed = self.designated(above)
        inherited = [one for one in self.made_by(above, closure, viewer, (*tried, known))
                     if self.can_see(one[0], one[1], home) and "private" not in one[1].modifiers and not any(
                         mine[1].label == one[1].label and {"override", "required"} & set(mine[1].modifiers)
                         for mine in found)]
        if any(self.targets[file] not in {self.targets[home], *self.testable[home]}
               and not {"public", "open"} & set(span.modifiers) for file, span, _ in needed):
            # Another target can't tell that all of them are there.
            inherited = [one for one in inherited if "convenience" not in one[1].modifiers]
        if any("convenience" not in span.modifiers for _, span, _ in own):
            overriding = Counter(s.label for _, s, _ in own if {"override", "required"} & set(s.modifiers))
            # One with none has `init()`.
            if Counter([span.label for _, span, _ in needed] or [""]) - overriding:
                return found
            inherited = [one for one in inherited if "convenience" in one[1].modifiers]
        return found + inherited

    def designated(self, known, tried=()):
        """The designated initialisers a class has, its superclass's when it
        declares none; empty when the package declares none."""
        own = [one for one in self.initialisers[known] if "convenience" not in one[1].modifiers]
        if own or known in tried:
            return own
        above = self.superclass(known)
        return self.designated(above, (*tried, known)) if above else []

    def only_called(self, closure, record, path):
        """Whether `record`'s type can only call `closure`, which its
        initialiser is given in the file `path`: none that the call can mean,
        by its arguments, can keep it, and there is one. One whose
        parameter's type says nothing doesn't count beside another, since that
        is seldom a function's, and alone keeps it. The initialiser Swift
        makes for a struct keeps it, but for a property with a result
        builder that isn't a function's."""
        known = self.home(record)
        only = []  # for each parameter that is a function's, whether it can only be called
        for file, _, parameters in self.made_by(known, closure, path):
            only += [self.only_calls(file, one) for one in self.given(closure, file, parameters)
                     if self.takes_closure(file, one)]
        if known not in self.with_own and self.properties[known]:
            file = self.properties[known][0][0]
            for one in self.given(closure, file, [span for _, span in self.properties[known]]):
                if self.takes_closure(file, one):
                    only.append(False)
                elif "builder" in one.modifiers:
                    only.append(True)
        return bool(only) and all(only)

    def can_be_void(self, path, span, name, tried=()):
        """Whether the type `name`, in what `span` is written with, is `Void`,
        by an alias too, or a generic type or its member, which can be."""
        names = written_path(name).split(".")
        if names[-1] == "Void" or span in tried:
            return True
        found = self.meaning(path, span, name=name)
        if found is None and len(names) > 1:  # what a generic type's member is, nothing says
            first = self.meaning(path, span, name=names[0])
            return first is not None and first[0] == "alias" and "generic" in first[1][0][1].modifiers
        if found is None or found[0] != "alias":
            return False
        return any("generic" in alias.modifiers
                   or (alias.name is not None and self.can_be_void(file, alias, alias.name, (*tried, span)))
                   for file, alias in found[1])

    def given(self, closure, path, parameters):
        """Those of an initialiser's `parameters` its call can give
        `closure` for: none when the call can't mean that initialiser. A
        first trailing closure is matched from the first parameter on, and
        before Swift 6 from the last one too."""
        found = set()
        for backward in {False, "" in closure.arguments}:
            parameter = self.match(closure, path, parameters, backward)
            if parameter is not None:
                found.add(parameter)
        return found

    def match(self, closure, path, parameters, backward):
        """The one of `parameters` that Swift matches `closure` with, going
        through the call's arguments in order; None when they don't fit."""
        labels, found, following = closure.arguments, None, 0
        trailing = labels.index("") if "" in labels else len(labels)
        last = len(parameters) - (len(labels) - trailing)  # what a first trailing closure is for, from the last one
        for index, parameter in enumerate(parameters):
            is_optional = bool({"default", "variadic"} & set(parameter.modifiers))
            fits = following < len(labels) and labels[following] == parameter.label
            has_inputs = following < len(labels) and self.has_inputs(path, parameter, closure.inputs[following])
            if following == trailing < len(labels):
                can_take = self.takes_closure(path, parameter)
                fits = has_inputs and (can_take is not False or "builder" in parameter.modifiers)
                if backward:
                    fits = fits and index >= last
                elif is_optional and fits:
                    # One that needs no argument is left out when a later one does.
                    after = labels[trailing + 1] if trailing + 1 < len(labels) else None
                    fits = not self.is_needed(path, parameters[index + 1:], after, can_take is None)
            elif fits and (not has_inputs or (
                    (following == closure.count or following > trailing) and "builder" not in parameter.modifiers
                    and self.takes_closure(path, parameter) is False)):
                return None
            if not fits:
                if not is_optional:
                    return None
                continue
            while True:
                found = parameter if following == closure.count else found
                following += 1
                # A variadic one takes the trailing closure after its own too.
                more = {"_"} if backward and index < last else {"_", ""}
                if "variadic" not in parameter.modifiers or following == len(labels) or labels[following] not in more:
                    break
        return found if following == len(labels) else None

    def has_inputs(self, path, parameter, count):
        """Whether a closure written with `count` inputs, or None for another
        argument, can be of the type of `parameter`, as far as is known. One
        with several can take a tuple apart."""
        needed = self.inputs(path, parameter)
        return None in (count, needed) or count == needed or (needed == 1 and count > 1)

    def inputs(self, path, span, tried=()):
        """How many inputs a closure of the type `span` is written with has;
        None when nothing says, or several aliases may."""
        if "function" in span.modifiers:
            is_void = any(self.can_be_void(path, span, name) for name in span.arguments)
            return None if is_void else span.count
        if span.name is None or span in tried:
            return None
        found = self.meaning(path, span)
        if found is None or found[0] != "alias" or len(found[1]) != 1:
            return None
        return self.inputs(*found[1][0], (*tried, span))

    def is_needed(self, path, parameters, label, is_unknown):
        """Whether one of `parameters`, up to the one with `label`, has to be
        given, or is a function's where the type before them `is_unknown`:
        that is seldom a function's."""
        for parameter in parameters:
            if parameter.label == label:
                return False
            if (not {"default", "variadic"} & set(parameter.modifiers)
                    or (is_unknown and self.takes_closure(path, parameter))):
                return True
        return False


def read_spans(probe, package, files):
    """{file: spans} of the package's `files`, from the probe's `spans` mode."""
    files = [package.spelled_paths.get(path, path) for path in files]
    with tempfile.TemporaryDirectory(prefix="coverage-check-") as scratch:
        request, answer = os.path.join(scratch, "files.json"), os.path.join(scratch, "spans.json")
        with open(request, "w", encoding="utf-8") as handle:
            json.dump({"root": package.root, "files": files}, handle)
        run([probe, "spans", request, "--output", answer])
        with open(answer, encoding="utf-8") as handle:
            read = json.load(handle)["files"]
    unread = [file["path"] for file in read if not file["readable"]]
    if unread:
        fail(f"the probe can't read {', '.join(unread)}")
    return {nfc(file["path"]): [Span(raw) for raw in file["spans"]] for file in read}


def build_probe():
    """The probe's binary, built from `Scripts/coupling-probe` in a copy
    outside the repository, which later runs use again until it changes."""
    source = os.path.join(os.path.dirname(os.path.abspath(__file__)), "coupling-probe")
    paths = [os.path.join(source, name) for name in ("Package.swift", "Package.resolved")]
    paths += sorted(glob.glob(os.path.join(source, "Sources", "**", "*.swift"), recursive=True))
    digest = hashlib.sha256()
    for path in paths:
        with open(path, "rb") as handle:
            digest.update(os.path.relpath(path, source).encode() + b"\0" + handle.read() + b"\0")
    copy = os.path.join(tempfile.gettempdir(), f"swiftstats-coupling-probe-{digest.hexdigest()[:16]}")
    binary = os.path.join(copy, ".build", "release", "coupling-probe")
    if not os.path.exists(binary):
        print(f"building the probe in {copy}, which takes some minutes", file=sys.stderr)
        for path in paths:
            target = os.path.join(copy, os.path.relpath(path, source))
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(path, target)
        run(["swift", "build", "-c", "release"], cwd=copy)
    return binary


class Mapping:
    """Entries placed on records, types and files, and the figures."""

    def __init__(self, package, demangle):
        self.package = package
        self.demangle = demangle
        self.entries_by_file = defaultdict(list)  # every entry with code in a kept file, mapped or not
        self.inactive = defaultdict(set)  # file -> the ranges of its skipped regions
        self.attached_types = defaultdict(list)  # type -> [(file, entry, type record)] attached to it
        self.classes = {}
        self.entries = defaultdict(list)  # record key -> [(name, code, skipped, regions of the entry)]
        self.placed = []  # (function, file, record key) of every entry mapped to a record
        self.attached_regions = defaultdict(lambda: defaultdict(list))
        self.attached_entries = []  # (function, path)
        self.unmapped = []
        self.skipped = defaultdict(set)
        self.saturated = set()
        self.file_lines = {}
        self.map()

    def spans(self, record):
        if record["kind"] == "topLevel":
            return self.package.statement_lines(record["file"])
        return set(range(record["range"]["start"]["line"], record["range"]["end"]["line"] + 1))

    def unmapped_entry(self, function, path, reason):
        first = function["regions"][0] if function["regions"] else [0, 0, 0, 0]
        return {
            "count": clamp(function["count"]), "endColumn": first[3], "endLine": first[2], "file": path,
            "name": function["name"], "reason": reason, "startColumn": first[1], "startLine": first[0],
        }

    def classify(self, filename):
        if filename not in self.classes:
            self.classes[filename] = self.package.classify(filename)
        return self.classes[filename]

    def map(self):
        package = self.package
        for file in package.export["files"]:
            self.classify(file["filename"])
        for function in package.export["functions"]:
            if not function["filenames"]:
                continue
            kind, path, module, reason = self.classify(function["filenames"][0])
            if kind == "unmapped":
                self.unmapped.append(self.unmapped_entry(function, path, reason))
            elif kind == "kept":
                self.place(function, path, module)
        for file in package.export["files"]:
            kind, path, _, _ = self.classes[file["filename"]]
            if kind != "kept":
                continue
            segments = segments_of(file["segments"])
            self.file_lines[path] = line_stats(segments)
            for segment in segments:
                if segment[2] >= INT64_MAX:
                    self.saturated.add((path, segment[0]))

    def place(self, function, path, module):
        regions = [Region(raw) for raw in function["regions"]]
        for region in regions:
            if region.count >= INT64_MAX:
                self.saturated.add((path, region.start[0]))
        skipped = [r for r in regions if r.kind == SKIPPED]
        for region in skipped:
            self.skipped[path].add((region.start[0], region.end[0]))
            self.inactive[path].add((region.start, region.end))
        in_file = [r for r in regions if r.kind == CODE and self.classify(function["filenames"][r.file_id])[1] == path]
        if in_file:
            self.entries_by_file[path].append(Entry(function["name"], in_file))
        expansion = len(function["filenames"]) > 1 or any(
            r.file_id != 0 or r.expanded_id != 0 or r.kind == EXPANSION for r in regions
        )
        code = [r for r in regions if r.kind == CODE]
        if expansion or not code:
            self.unmapped.append(self.unmapped_entry(function, path, EXPANSION_REASON if expansion else NO_CODE))
            return
        records = self.package.records_by_file[path]
        top_level = next((r for r in records if r["kind"] == "topLevel"), None)
        mains = (f"{self.package.modules[module]}_main", "main", ASYNC_MAIN)
        if top_level is not None and nfc(function["name"]) in mains:
            statements = self.package.statement_lines(path)
            own = [r for r in code if r.start[0] in statements]
            # No region on a statement line: the record gets no entry (null).
            if own:
                self.entries[top_level["key"]].append((function["name"], own, skipped, regions))
                self.placed.append((function, path, top_level["key"]))
            # Statement lines no region spans are in a top-level `#if` with
            # no active clause (the compiler emits nothing): skipped.
            start = None
            for line in sorted(statements) + [None]:
                spanned = line is not None and any(r.start[0] <= line <= r.end[0] for r in regions)
                if line is not None and not spanned and start is not None and line == end + 1:
                    end = line
                    continue
                if start is not None:
                    self.skipped[path].add((start, end))
                    start = None
                if line is not None and not spanned:
                    start = end = line
            rest = [r for r in code if r.start[0] not in statements]
            if rest:
                self.attached_regions[("file", path)][path] += rest
            return
        anchor = code[0].start
        statements = self.package.statement_lines(path) if top_level is not None else set()
        holding = []
        for record in records:
            start, end = record_range(record)
            if start <= anchor <= end and (record["kind"] != "topLevel" or anchor[0] in statements):
                holding.append(record)
        if holding:
            record = min(holding, key=lambda r: (_negated(record_range(r)[0]), record_range(r)[1], nfc_bytes(r["key"])))
            last = (code[0].end[0], code[0].end[1] - 1)
            if last > record_range(record)[1]:
                self.unmapped.append(self.unmapped_entry(function, path, PAST_RECORD))
                return
            self.entries[record["key"]].append((function["name"], code, skipped, regions))
            self.placed.append((function, path, record["key"]))
            return
        record = self.type_at(path, anchor)
        key = ("file", path) if record is None else ("type", self.package.type_owner(record))
        if record is not None:
            self.attached_types[key].append((path, Entry(function["name"], code), record))
        self.attached_regions[key][path] += code
        self.attached_entries.append((function, path))

    def type_at(self, path, point):
        """The innermost type record of `path` holding `point`, or None."""
        holding = [r for r in self.package.types_by_file[path] if record_range(r)[0] <= point <= record_range(r)[1]]
        return min(holding, key=lambda r: (_negated(record_range(r)[0]), record_range(r)[1], nfc_bytes(r["name"])),
                   default=None)

    # ---- figures

    def add_marks(self, report, spans):
        """Adds what `report` holds from scan schema 12 on: each file's
        `markers` and `generated`, and each attachment's `onUse` and
        `generated`. `spans` is the probe's reading of the production files."""
        names = TypeNames(self.package, spans, self.type_at, self.runs)
        marks = {path: SourceMarks(spans[path], self.entries_by_file[path], self.inactive[path],
                                   Getters(spans, path, names))
                 for path in self.file_lines}
        generated = {file["path"] for file in self.package.scan["files"] if file["generated"]}
        for item in report["files"]:
            item["markers"] = marks[item["file"]].lines(self.file_lines[item["file"]])
            item["generated"] = item["file"] in generated
        for item in report["attachments"]:
            key = (item["attachedTo"], item["owner"])
            files = set(self.attached_regions.get(key, ())) | {path for path, _ in self.attachment_lines[key]}
            item["generated"] = files <= generated
            regions = defaultdict(list)
            for path, entry, record in self.attached_types[key]:
                def only_calls(closure, path=path, record=record):
                    return names.only_called(closure, record, path)

                if marks[path].runs_on_use(entry, record, only_calls):
                    regions[path] += entry.code
            item["onUse"] = tally(r.count for per_file in regions.values() for r in deduplicated(per_file))

    def runs(self, path, span):
        """How often the initialiser `span` ran, or None when the compiler
        left it out, as it does in a branch of an `#if` it doesn't take. In a
        file with no entry at all nothing says either, so then 1."""
        entries = self.entries_by_file[path]
        own = [entry.code[0].count for entry in entries if span.holds(entry.start) and entry.end == span.end]
        return max(own, default=None) if entries else 1

    def linked_modules(self):
        return {module for kind, _, module, _ in self.classes.values() if kind in ("kept", "unmapped")}

    def nested_spans(self, record):
        start, end = record_range(record)
        spans = []
        for other in self.package.records_by_file[record["file"]]:
            o_start, o_end = record_range(other)
            if other["key"] != record["key"] and start <= o_start and o_end <= end:
                spans.append(self.spans(other))
        return spans

    def record_lines(self, record, entries):
        """{line: (count, partly)} by the per-function rule over the
        record's deduplicated regions, minus wrap-only lines in nested
        records."""
        regions = deduplicated([r for entry in entries for r in entry[1]])
        skipped = deduplicated([r for entry in entries for r in entry[2]])
        lines = line_stats(build_segments(regions + skipped, max))
        starts = {r.start[0] for r in regions}
        nested = self.nested_spans(record)
        return {
            line: value for line, value in lines.items()
            if line in starts or not any(line in span for span in nested)
        }, regions

    def report(self, profiles):
        package = self.package
        linked = self.linked_modules()
        containers = package.containers
        records = []
        self.lines_by_record = {}
        functions = defaultdict(list)
        for function, _, key in self.placed:
            functions[key].append(function)
        for record in sorted(package.records, key=lambda r: nfc_bytes(r["key"])):
            entries = self.entries.get(record["key"], [])
            if not entries:
                reason = None if record["key"] in containers else (NO_DATA if record["module"] in linked else NOT_LINKED)
                item = {"key": record["key"], "testTargets": []}
                if reason is not None:
                    item["reason"] = reason
                records.append(item)
                continue
            lines, regions = self.record_lines(record, entries)
            self.lines_by_record[record["key"]] = lines
            targets = sorted(b for b, counts in profiles.items()
                             if any(entry_count(counts, function) > 0 for function in functions[record["key"]]))
            records.append({
                "key": record["key"],
                "lines": tally(count for count, _ in lines.values()),
                "regions": tally(r.count for r in regions),
                "testTargets": targets,
            })

        attachment_lines = defaultdict(list)
        self.attachment_lines = defaultdict(set)
        for path in sorted(self.file_lines):
            spanned = set()
            for record in package.records_by_file[path]:
                spanned |= self.spans(record)
            for line, (count, _) in sorted(self.file_lines[path].items()):
                if line in spanned:
                    continue
                key = self.line_owner(path, line)
                attachment_lines[key].append(count)
                self.attachment_lines[key].add((path, line))
        attachments = []
        for key in sorted(set(self.attached_regions) | set(attachment_lines), key=lambda k: (k[0], nfc_bytes(k[1]))):
            regions = [r for per_file in self.attached_regions.get(key, {}).values() for r in deduplicated(per_file)]
            attachments.append({
                "attachedTo": key[0], "lines": tally(attachment_lines.get(key, [])), "owner": key[1],
                "regions": tally(r.count for r in regions),
            })

        names = self.demangle(sorted({u["name"] for u in self.unmapped}))
        unmapped = []
        for item in sorted(self.unmapped, key=lambda u: (nfc_bytes(u["file"]), u["startLine"], u["startColumn"],
                                                 nfc_bytes(u["name"]))):
            item = dict(item)
            if names.get(item["name"]) is not None:
                item["demangled"] = names[item["name"]]
            unmapped.append(item)

        dropped = {"build": 0, "otherLanguage": 0, "otherPackage": 0, "outsideRoot": 0, "testFiles": 0}
        for file in package.export["files"]:
            kind = self.classes[file["filename"]][0]
            key = "testFiles" if kind == "testFile" else kind
            if key in dropped:
                dropped[key] += 1
        return {
            "attachments": attachments,
            "bundles": sorted(package.bundles),
            "dropped": dropped,
            "files": [
                {
                    "file": path,
                    "lines": runs(self.file_lines[path]),
                    "skipped": [{"end": end, "start": start} for start, end in sorted(self.skipped.get(path, ()))],
                }
                for path in sorted(self.file_lines, key=nfc_bytes)
            ],
            "records": records,
            "saturated": [{"file": f, "line": l} for f, l in sorted(self.saturated, key=lambda s: (nfc_bytes(s[0]), s[1]))],
            "unmapped": unmapped,
        }

    def line_owner(self, path, line):
        holding = [
            t for t in self.package.types_by_file[path]
            if t["range"]["start"]["line"] <= line <= t["range"]["end"]["line"]
        ]
        if not holding:
            return ("file", path)
        record = min(holding, key=lambda r: (_negated(record_range(r)[0]), record_range(r)[1], nfc_bytes(r["name"])))
        return ("type", self.package.type_owner(record))


def _negated(point):
    return (-point[0], -point[1])


# --------------------------------------------------------------------------
# Tools: profiles per test target, demangling, lcov, report


def normalised(name):
    """A profile name without the source path llvm-profdata puts before a
    local-linkage function's mangled name."""
    match = re.search(r"[:;]((?:_?\$s|\$S).*)$", name)
    return match.group(1) if match else name


def entry_count(counts, function):
    """How often `counts`, {name: entry count}, says the export's `function`
    was entered. Two programs can each have an `async_Main`, which
    llvm-profdata tells apart by the source path in front, so the name with
    its path is looked up before the name alone."""
    located = [f"{function['filenames'][0]}{separator}{function['name']}" for separator in ":;"]
    found = [counts[name] for name in located if name in counts]
    return max(found) if found else counts.get(function["name"], 0)


def profiles_by_bundle(package):
    """{bundle: {name: entry count}}, by the names `normalised` gives, from
    the per-process profiles the collector merged (`<signature>.profdata`),
    each tied to the bundle whose test module's functions it ran most."""
    show = defaultdict(dict)
    for path in sorted(glob.glob(os.path.join(package.build, "*.profdata"))):
        signature = os.path.basename(path)[: -len(".profdata")]
        if not signature.isdigit():
            continue
        name = None
        for line in run([package.tools["llvm-profdata"], "show", "--all-functions", "--counts", path]).splitlines():
            header = re.match(r"^  (\S.*):$", line)
            if header:
                name = normalised(header.group(1))
                continue
            count = re.match(r"^    Function count: (\d+)$", line)
            if count and name is not None:
                show[signature][name] = clamp(count.group(1))
    result = {bundle: {} for bundle in package.bundles}
    prefixes = {bundle: mangled_module(package, package.spelled_modules.get(bundle, bundle))
                for bundle in package.bundles}
    for signature, counts in sorted(show.items()):
        hits = {}
        for bundle in package.bundles:
            hits[bundle] = sum(1 for n, c in counts.items() if c > 0 and n.startswith(prefixes[bundle]))
        best = max(hits.values()) if hits else 0
        owners = [b for b, h in hits.items() if h == best]
        if best == 0 or len(owners) != 1:
            fail(f"the profiles with signature {signature} can't be tied to one test bundle: {hits}")
        for name, count in counts.items():
            result[owners[0]][name] = max(result[owners[0]].get(name, 0), count)
    return result


def started_programs(package):
    """{name: entry count} of the functions that ran in the raw profiles no
    test bundle wrote, by the names `normalised` gives. The collector keeps
    a merged profile only for the signatures that are a bundle's."""
    counts = {}
    for path in sorted(glob.glob(os.path.join(glob.escape(package.build), "out", "**", "codecov", "*.profraw"),
                                 recursive=True)):
        match = re.match(r"^(?:XCTest|Swift Testing)(\d+)_\d+\.\d+\.profraw$", os.path.basename(path))
        if match is None:
            fail(f"{path} has a name the collector rejects")
        if os.path.exists(os.path.join(package.build, match.group(1) + ".profdata")) or os.path.getsize(path) == 0:
            continue
        name = None
        for line in run([package.tools["llvm-profdata"], "show", "--all-functions", "--counts", path]).splitlines():
            header = re.match(r"^  (\S.*):$", line)
            if header:
                name = normalised(header.group(1))
                continue
            count = re.match(r"^    Function count: (\d+)$", line)
            if count and name is not None and int(count.group(1)) > 0:
                counts[name] = max(counts.get(name, 0), clamp(count.group(1)))
    return counts


def mangled_module(package, module):
    """How the names Swift mangles in `module` begin, from a function the
    compiler mangles there. Its name is longer than the module's, since one
    equal to it, or to a word of it, isn't written out."""
    name = "z" * (len(module) + 1)
    source = run([package.tools["swift"], "-frontend", "-emit-silgen", "-parse-stdlib", "-parse-as-library",
                  "-module-name", module, "-"], stdin=f"func {name}() {{}}")
    return re.search(rf"@(\$s\S+){len(name)}{name}yyF\b", source).group(1)


def demangler(package):
    cache = {}

    def demangle(names):
        missing = [n for n in names if n not in cache]
        if missing:
            output = run([package.tools["swift"], "demangle", "--compact"], stdin="\n".join(missing) + "\n")
            lines = output.split("\n")
            for name, text in zip(missing, lines):
                cache[name] = nfc(text)
        return {n: cache[n] for n in names}

    return demangle


def lcov_lines(package):
    """{export filename: {line: count}} from `llvm-cov export -format=lcov`."""
    output = run([package.tools["llvm-cov"], "export", "-format=lcov", "-instr-profile", package.profdata,
                  *package.objects()])
    files = {}
    current = None
    for line in output.splitlines():
        if line.startswith("SF:"):
            current = files.setdefault(line[3:], {})
        elif line.startswith("DA:") and current is not None:
            number, count = line[3:].split(",")[:2]
            current[int(number)] = clamp(count)
    return files


def report_rows(package, filenames):
    """{(filename, mangled name): (regions, missed regions, lines, missed
    lines)} from `llvm-cov report -show-functions` over `filenames`. Two
    modules can each have an entry named `async_Main`."""
    rows = {}
    filename = None
    for start in range(0, len(filenames), 200):
        output = run([package.tools["llvm-cov"], "report", "-show-functions", "-instr-profile", package.profdata,
                      *package.objects(), *filenames[start:start + 200]])
        for line in output.splitlines():
            if line.startswith("File '"):
                filename = line[len("File '"):].rpartition("'")[0]
                continue
            parts = line.split()
            if len(parts) < 7 or parts[0] in ("Name", "TOTAL", "File") or parts[0].startswith("-"):
                continue
            try:
                row = (int(parts[1]), int(parts[2]), int(parts[4]), int(parts[5]))
            except ValueError:
                continue
            rows[filename, parts[0]] = row
    return rows


# --------------------------------------------------------------------------
# 1d: names


# The demangler's node for each accessor: its name in demangled text, and the
# keywords that write it.
ACCESSOR_NODES = {
    "Getter": ("getter", {"get"}), "Setter": ("setter", {"set"}),
    "ModifyAccessor": ("modify", {"_modify", "modify"}), "ReadAccessor": ("read", {"_read", "read"}),
    "YieldingMutateAccessor": ("yielding_mutate", {"mutate"}),
    "YieldingBorrowAccessor": ("yielding_borrow", {"borrow"}),
    "MutateAccessor": ("mutate", {"mutate"}), "BorrowAccessor": ("borrow", {"borrow"}),
    "WillSet": ("willset", {"willSet"}), "DidSet": ("didset", {"didSet"}),
    "UnsafeAddressor": ("unsafeAddressor", {"unsafeAddress"}),
    "UnsafeMutableAddressor": ("unsafeMutableAddressor", {"unsafeMutableAddress"}), "InitAccessor": ("init", {"init"}),
}
ACCESSOR_KEYWORDS = dict(ACCESSOR_NODES.values())
# Nodes that only wrap the context they are in, their first child.
CLOSURES = {"ExplicitClosure", "ImplicitClosure", "DefaultArgumentInitializer"}
WRAPPERS = CLOSURES | {"Static"}
NOMINAL_TYPES = {"Class", "Structure", "Enum", "Protocol", "TypeAlias", "OtherNominalType"}
# The types sugar stands for.
SUGARED = ("Dictionary", "InlineArray", "Array", "Optional")
# The start of what an inline array's brackets hold: its count, a number or, in
# a type alias, a name (`[n of T]`). A type can be named `of` (`[any of & P]`).
INLINE_COUNT = re.compile(r"\s*(?:-?[0-9]|(?!(?:any|some)\s)[\w$]+\s+of\b)")
# A type alias's name and what it stands for, up to the end of the line.
ALIAS = re.compile(r"\btypealias\s+(`[^`\n]+`|[\w$]+)\s*(?:<[^=\n]*>\s*)?=\s*([^;}\n]*)")
# Nodes around the property whose initial value the entry is.
INITIAL_VALUES = {"Initializer", "PropertyWrapperBackingInitializer", "PropertyWrappedFieldInitAccessor"}
# Nodes beside a declaration's own: attributes and suffixes of its symbol.
BESIDE = {"Suffix", "ObjCAttribute", "BackDeploymentFallback"}
OPERATORS = {"InfixOperator": "infix", "PrefixOperator": "prefix", "PostfixOperator": "postfix"}
# Declarations whose node holds no name.
NAMELESS = {
    "Allocator": "init", "Constructor": "init", "Deallocator": "deinit", "IsolatedDeallocator": "deinit",
    "Destructor": "deinit", "Subscript": "subscript",
}

# A Swift name: any non-ASCII character can be in one, such as an emoji.
NAME = r"(?!\d)[\w$\x80-\U0010ffff]+"
# A run of the characters operators are made of (The Swift Programming
# Language, "Operators").
OPERATOR_NAME = re.compile(
    "[-/=+!*%<>&|^~?.\u00a1-\u00a7\u00a9\u00ab\u00ac\u00ae\u00b0\u00b1\u00b6\u00bb\u00bf\u00d7\u00f7"
    "\u2016\u2017\u2020-\u2027\u2030-\u203e\u2041-\u2053\u2055-\u205e\u2190-\u23ff\u2500-\u2775\u2794-\u2bff"
    "\u2e00-\u2e7f\u3001-\u3003\u3008-\u3020\u3030\u0300-\u036f\u1dc0-\u1dff\u20d0-\u20ff\ufe00-\ufe0f"
    "\ufe20-\ufe2f\U000e0100-\U000e01ef]+"
)


# Names in backticks that can't stand without them, such as `opens (slowly)`,
# and the plain word each is read as, so no part of one is taken for syntax.
STAND_INS = {}
STAND_IN = re.compile("_\u02bb(\\d+)\u02bb")


def plain_word(name):
    """The word to read `name`, written without its backticks, as: itself
    when it needs none (`default`), else its stand-in."""
    if re.search(r"^\d|[^\w$\x80-\U0010ffff]", name) is None:
        return name
    return STAND_INS.setdefault(name, f"_\u02bb{len(STAND_INS)}\u02bb")


def plain_names(text):
    """`text` with every name in backticks as one plain word."""
    return re.sub(r"`([^`\n]+)`", lambda match: plain_word(match.group(1)), text)


def spelled(text):
    """`text` with the stand-ins of `plain_names` as the names they stand for."""
    names = list(STAND_INS)
    return STAND_IN.sub(lambda match: f"`{names[int(match.group(1))]}`", text)


def backing_name(word):
    """The plain word of `_<name>`, where a property wrapper keeps the
    property whose plain word is `word`."""
    stand_in = STAND_IN.fullmatch(word)
    return plain_word("_" + (list(STAND_INS)[int(stand_in.group(1))] if stand_in else word))


def names_and_file(record):
    """Matches a record key's names in backticks and, outside them, the
    ` @ <file>` of a file-scoped declaration (a path can hold a backtick)."""
    return re.compile(r"`[^`\n]+`|" + re.escape(" @ " + record["file"]))


def plain_key(record, key):
    """`key`, the record's own or one it is nested in, without its file and
    with every name in backticks as one plain word."""
    return names_and_file(record).sub(
        lambda match: plain_names(match.group(0)) if match.group(0)[0] == "`" else "", key)


def parent_key(record, key):
    """The key of the declaration `key` is nested in, None when it is nested
    in none; `key` is the record's own or one it is nested in. A subscript's
    accessor, `subscript(…) / { get }`, is nested in what its subscript is."""
    blank = names_and_file(record).sub(lambda match: "x" * len(match.group(0)), key)
    end = blank.rfind(" / ")
    if end >= 0 and blank.startswith("{", end + 3):
        end = blank.rfind(" / ", 0, end)
    return key[:end] if end >= 0 else None


def opens_generic(text, index):
    """Whether the `<` at `index` opens generic arguments: it follows a
    name, a `>` or a `)`, never a `.` (an operator such as `.<`)."""
    return index > 0 and (text[index - 1].isalnum() or text[index - 1] in "_$>)" or text[index - 1] > "\x7f")


def split_top(text, separator):
    """`text` split at `separator` where no bracket is open (`->` closes no
    angle bracket)."""
    parts = []
    stack = []
    start = 0
    index = 0
    while index < len(text):
        char = text[index]
        if char in "([":
            stack.append(char)
        elif char in ")]":
            while stack and stack[-1] == "<":
                stack.pop()
            if stack:
                stack.pop()
        elif char == "<" and opens_generic(text, index):
            stack.append("<")
        elif char == ">" and stack and stack[-1] == "<" and text[index - 1] != "-":
            stack.pop()
        if not stack and text.startswith(separator, index):
            parts.append(text[start:index])
            index += len(separator)
            start = index
            continue
        index += 1
    parts.append(text[start:])
    return parts


def balanced_group(text, start):
    """The text inside the parentheses opening at `start`, and the index after."""
    depth = 0
    for index in range(start, len(text)):
        depth += text[index] == "("
        depth -= text[index] == ")"
        if depth == 0:
            return text[start + 1:index], index + 1
    return text[start + 1:], len(text)


def labels_of(parameters):
    """Argument labels of a parameter list, `_` where there is none."""
    if not parameters.strip():
        return []
    labels = []
    for parameter in split_top(parameters, ", "):
        match = re.match(rf"^\s*({NAME}): ", parameter)
        labels.append(match.group(1) if match else "_")
    return labels


class Node:
    """A node of `swift demangle --tree-only`: its kind, text and children."""

    __slots__ = ("kind", "text", "children")

    def __init__(self, kind, text):
        self.kind = kind
        self.text = text
        self.children = []

    def child(self, *kinds):
        return next((child for child in self.children if child.kind in kinds), None)


def demangled_trees(package, names):
    """{mangled name: the node its tree starts with, None when it has none}.
    The text form can't be read for certain: a local function named
    `closure` and a closure are both `closure #1 () -> ()` in it."""
    trees = dict.fromkeys(names)
    path = []
    current = None
    for line in run([package.tools["swift"], "demangle", "--tree-only"], stdin="\n".join(names) + "\n").split("\n"):
        header = re.match(r"^Demangling for (.*)$", line)
        if header:
            current = header.group(1)
            path = []
            continue
        match = re.match(r'^((?:  )*)kind=(\w+)(?:, text="(.*)"|, index=\d+)?$', line)
        if match is None or current not in trees:
            continue
        # The demangler writes the spaces of a name as U+00A0.
        node = Node(match.group(2), nfc(match.group(3) or "").replace("\u00a0", " "))
        depth = len(match.group(1)) // 2
        del path[depth:]
        if path:
            path[-1].children.append(node)
        else:
            trees[current] = node
        path.append(node)
    return trees


def node_name(node):
    """The plain word of the name a node holds, and whether it is a local
    declaration's; (None, False) when it isn't a name."""
    if node.kind in ("LocalDeclName", "PrivateDeclName") and len(node.children) == 2:
        return node_name(node.children[1])[0], node.kind == "LocalDeclName"
    if node.kind == "RelatedEntityDeclName":  # the error struct made for an Objective-C error enum
        return node_name(node.children[-1])
    if node.kind in OPERATORS:
        return node.text, False
    if node.kind != "Identifier":
        return None, False
    ticked = re.fullmatch(r"`(.+)`", node.text)
    return plain_word(ticked.group(1) if ticked else node.text), False


def node_labels(node):
    """Argument labels of a function, initializer or subscript node, `_`
    where there is none. It has no label list when it takes no arguments,
    and an empty one when no argument has a label."""
    labels = node.child("LabelList")
    if labels is None:
        return []
    if labels.children:
        return [node_name(label)[0] or "_" for label in labels.children]
    kind = node.child("Type")
    while kind is not None and kind.kind != "ArgumentTuple":
        kind = kind.child("ArgumentTuple") or kind.child("Type", "FunctionType", "DependentGenericType")
    arguments = kind.children[0].children[0] if kind is not None else None
    if arguments is None:
        return None
    return ["_"] * (len(arguments.children) if arguments.kind == "Tuple" else 1)


def holding_type(node):
    """The module, type path, context and type's module of the types around a
    member whose context is `node`. The context is None unless the outermost
    type is a local one, whose modules are None. An extension's module is its
    own, not the extended type's. None when `node` is no type or module."""
    module = None
    names = []
    while True:
        if node.kind == "Module":
            return module or node.text, ".".join(names), None, node.text
        if node.kind == "Extension":
            module = module or node.children[0].text
            node = node.children[1]
        elif node.kind == "Type":
            node = node.children[0]
        elif node.kind in NOMINAL_TYPES:
            name, is_local = node_name(node.children[1])
            if name is None:
                return None
            names.insert(0, name)
            node = node.children[0]
            if is_local:
                return None, ".".join(names), node, None
        else:
            return None


def named_types(node):
    """The path and module of each type `node` and the nodes in it name."""
    held = holding_type(node) if node.kind in NOMINAL_TYPES else None
    if held is not None and held[2] is None:
        yield held[1], held[3]
    for child in node.children:
        yield from named_types(child)


def is_defer(node):
    """Whether `node` is the body of a `defer`, a local function `$defer` to
    the compiler."""
    return node.kind == "Function" and node_name(node.children[1]) == ("$defer", True)


def read_context(node):
    """The innermost context of a demangled entry, from `node` outwards,
    that isn't a closure or default argument, as a dict whose kind is one
    of:
      topLevel      top-level code: module (None when not known);
      member        a member or global: module, typePath, typeModule (the
                    module that declares the type), base, labels (None for a
                    variable or an operator), accessor;
      local         a local function or variable: base, labels, accessor,
                    outer (the node of its context);
      localMember   a member of a local type or of a type nested in one:
                    typePath (from the local type on), base, labels,
                    accessor, outer (the node of the local type's context);
      unknown       anything else: text.
    `initial` is true for a stored property's or global's initial value, and
    `inClosure` when the context is that of a closure in it."""
    in_closure = False
    while node.kind in WRAPPERS or is_defer(node):
        in_closure = in_closure or node.kind in CLOSURES
        node = node.children[0]
    if node.kind == "Module":
        return {"kind": "topLevel", "module": node.text, "inClosure": in_closure}
    if node.kind in INITIAL_VALUES:
        return dict(read_context(node.children[0]), initial=True)
    unknown = {"kind": "unknown", "text": node.kind, "initial": False}
    accessor = None
    if node.kind in ACCESSOR_NODES:
        accessor = ACCESSOR_NODES[node.kind][0]
        node = node.children[0]
    is_local = False
    if node.kind in NAMELESS:
        base = NAMELESS[node.kind]
    elif node.kind in ("Function", "Variable"):
        base, is_local = node_name(node.children[1])
    else:
        return unknown
    if base is None:
        return unknown
    operator = (node.child("PrivateDeclName") or node).child(*OPERATORS)
    has_labels = node.kind != "Variable" and operator is None and base != "deinit"
    parsed = {
        "base": base, "labels": node_labels(node) if has_labels else None, "accessor": accessor, "initial": False,
        "fixity": OPERATORS[operator.kind] if operator else None,
        "word": {"Function": "func", "Variable": "var"}.get(node.kind, base),
    }
    if is_local:
        return dict(parsed, kind="local", outer=node.children[0])
    held = holding_type(node.children[0])
    if held is None:
        return unknown
    module, type_path, outer, type_module = held
    kind = "member" if outer is None else "localMember"
    return dict(parsed, kind=kind, module=module, typePath=type_path, outer=outer, typeModule=type_module)


def entry_context(name, tree):
    """`read_context` of the entry `name`, whose demangled tree is `tree`."""
    if tree is None:
        if name in ("main", ASYNC_MAIN):
            return {"kind": "topLevel", "module": None}
        if name.endswith("_main"):
            return {"kind": "topLevel", "module": name[: -len("_main")] or None}
        return {"kind": "unknown", "text": name}
    nodes = [child for child in tree.children if child.kind not in BESIDE]
    return read_context(nodes[0]) if len(nodes) == 1 else {"kind": "unknown", "text": name}


def is_closure(tree):
    """Whether the entry whose tree is `tree` is a closure's or a default
    argument's, not that of the declaration around it."""
    return tree is not None and any(child.kind in CLOSURES for child in tree.children)


def skip_generic_clause(text):
    """`text` after the generic clause it opens with, such as `(_: T)` for
    `<T: Equatable>(_: T)`; `text` itself when it opens with none."""
    if not text.startswith("<"):
        return text
    depth = 0
    for index, char in enumerate(text):
        if char == "<":
            depth += 1
        elif char == ">" and text[index - 1] != "-":
            depth -= 1
            if depth == 0:
                return text[index + 1:]
    return text


# Where a key's declaration starts: at its start or after a `::`, which its
# types can hold too (`Swift::Int`, a module selector).
DECLARATION = re.compile(
    r"(?:^|::)(?=(?:(?:static|class|prefix|postfix|infix) )*"
    r"(?:(?:func|let|var) |case .* <default>|(?:init|subscript)[?!(<]|deinit$|<(?:attributes|top-level code)>))"
)
def function_name(text):
    """The name `text`, what follows `func`, starts with. As swiftc reads
    it, a `<` that ends an operator opens the generic clause when a name
    follows: `<<T>(…)` is `<` with the clause `<T>`."""
    operator = OPERATOR_NAME.match(text)
    if operator is None:
        return re.match(f"(?:{NAME})?", text).group(0)
    name = operator.group(0)
    return name[:-1] if len(name) > 1 and name[-1] == "<" and re.match(NAME, text[len(name):]) else name


def parse_declaration(text):
    """What a record key's declaration declares: its keyword (`var` for a
    `let`), base name, labels, accessor kind and, for an operator, fixity."""
    modifiers = re.match(r"^(?:(?:static|class|prefix|postfix|infix) )*", text).group(0)
    text = text[len(modifiers):]
    accessor = re.search(r"\{ (\w+) \}$", text)
    word = re.match(r"^(?:(?:func|let|var)(?= )|init|deinit|subscript)", text)
    word = word.group(0) if word else None
    rest = text[len(word or ""):].lstrip(" ?!") if word not in ("func", "let", "var") else text[len(word) + 1:]
    base = word
    if word == "func":
        base = function_name(rest)
        rest = rest[len(base):]
    elif word in ("let", "var"):
        base = re.match(f"(?:{NAME})?", rest).group(0)
        rest = ""
        word = "var"
    rest = skip_generic_clause(rest)
    return {
        "word": word, "base": base, "labels": labels_of(balanced_group(rest, 0)[0]) if rest.startswith("(") else None,
        "accessor": accessor.group(1) if accessor else None,
        "fixity": next((name for name in modifiers.split() if name in ("prefix", "postfix")), "infix"),
    }


def key_chain(record, key):
    """The module of `key`, the record's own or one it is nested in, and its
    declarations, outermost first, each with the type path before it:
    `M::T::func f() / L::func g()` is (M, [(T, func f()), (L, func g())]). A
    subscript's accessor `subscript(…) / { get }` is one declaration. The
    file a key names for file-scoped declarations, `#if` conditions, and
    what tells repeated keys apart (` #2`, `:12:5`) are dropped."""
    module, _, rest = plain_key(record, key).partition("::")
    rest = re.sub(r" #if .*?(?= / |$)", "", rest)
    elements = []
    for element in rest.split(" / "):
        element = re.sub(r"(?: #\d+|:\d+)+$", "", element)
        if element.startswith("{") and elements:
            elements[-1] += " " + element
        else:
            elements.append(element)
    chain = []
    for element in elements:
        start = DECLARATION.search(element)
        chain.append((element[:start.start()], element[start.end():]) if start else ("", element))
    return module, chain


def compare_member(parsed, own, record_kind):
    """Why a demangled member (base, labels, accessor) isn't the declaration
    `own`; None when it is."""
    if record_kind == "subscript" and parsed["accessor"] and parsed["base"] == "subscript":
        own = dict(own, accessor=own["accessor"] or "get")
    if parsed["base"] != own["base"]:
        return f"base name {parsed['base']} is not {own['base']}"
    if parsed["word"] != own["word"]:
        return f"{parsed['word']} {parsed['base']} is not {own['word']} {own['base']}"
    if parsed["fixity"] not in (None, own["fixity"]):
        return f"{parsed['fixity']} operator {parsed['base']} is not {own['fixity']}"
    if parsed["accessor"] or own["accessor"]:
        if parsed["accessor"] is None or own["accessor"] not in ACCESSOR_KEYWORDS[parsed["accessor"]]:
            return f"accessor {parsed['accessor']} is not {own['accessor']}"
    if parsed["labels"] is not None and own["labels"] is not None and parsed["labels"] != own["labels"]:
        return f"labels ({':'.join(parsed['labels'])}) are not ({':'.join(own['labels'])})"
    return None


def bound_names(bindings):
    """The names the binding patterns `bindings` bind, each with its type
    after it: `(a, (x: b, _)): (Int, (x: Int, Int))` binds a and b."""
    names = []
    for binding in bindings:
        if binding.startswith("("):
            pattern, _ = balanced_group(binding, 0)
        else:
            pattern = binding.partition(":")[0]
        names += [match.group(0) for match in re.finditer(NAME, pattern) if not pattern.startswith(":", match.end())]
    return names


def module_agreement(package, module, target):
    """Why `module` isn't the module SwiftPM builds `target` as; None when it
    is. SwiftPM puts `_` for a leading digit and for each scalar that can't be
    in a C99 identifier (`my-lib` is `my_lib`), so the target's name counts as
    it is spelled: a combining accent is a scalar of its own. Which non-ASCII
    ones can is a long table, so each of those may be itself or `_` here."""
    pattern = re.sub(
        "[^A-Za-z0-9_]", lambda match: "_" if match.group(0).isascii() else f"[_{match.group(0)}]",
        re.sub("^[0-9]", "_", package.spelled_targets.get(target, target)),
    )
    return None if re.fullmatch(pattern, module) else f"module {module} is not {target}"


def written_path(text):
    """The path of the type `text` spells, that of an extension as written
    and of types nested in it, as demangled names have it: without generic
    arguments and parentheses, with `Swift.Array` for `[T]` and the like. A
    module in front of the first name stays (`Core::Box<Int>` is `Core.Box`)."""
    path = []
    for part in split_top(plain_names(text), "."):
        if part[-1:] in ("?", "!"):
            path = ["Swift", "Optional"]
        elif part.startswith("["):
            inner = part[1:-1].replace("::", ".")
            is_dictionary = len(split_top(inner, ":")) > 1
            path = ["Swift", "InlineArray" if INLINE_COUNT.match(inner) else "Dictionary" if is_dictionary else "Array"]
        elif part.startswith("("):
            path = [written_path(balanced_group(part, 0)[0])]
        else:
            names = part.partition("<")[0].split("::")
            path += names if not path else names[-1:]
    return ".".join(path)


def can_name(package, path, own, module, tried=()):
    """Whether an extension of `path` can be one of the type `own` that
    `module` declares, though its path is another. No demangled name has an
    alias (`TimeInterval`), the Swift name of an Objective-C type
    (`FileManager` is `NSFileManager`) or a module that re-exports a type
    (`Foundation.CGFloat`), so a path none has can be any type's. One that is
    some type's can also be the Swift name of an Objective-C type, or an
    alias whose declaration in the package leads to `own`."""
    if path not in package.nominal or (module.startswith("__C") and own.endswith(path.replace(".", ""))):
        return True
    return any(
        f".{module}.{own}".endswith(f".{target}") or can_name(package, target, own, module, (*tried, path))
        for target in package.alias_targets(path) if target not in tried and target != path)


def type_agreement(package, parsed, record, written):
    """Why the type of the member `parsed` isn't the one `written`, a type
    path of the record's key, names; None when it is. In an extension, its
    generic arguments aren't compared, and one path must be the same type in
    the whole file."""
    own = parsed["typePath"]
    written = plain_names(written)
    why = f"type {own or '(none)'} is not {written or '(none)'}"
    depth = package.depth_in_extension(record)
    if depth is None:
        return why if written != own else None
    # The path of a type nested in an extension with a `where` clause follows
    # the clause: `Box where T == Int.Lid`.
    path, where, _ = written.partition(" where ")
    names = split_top(written, ".")
    owns = own.split(".")
    split = len(owns) - depth
    if split < 1 or owns[split:] != names[len(names) - depth:]:
        return why
    path = written_path(path if where else ".".join(names[:len(names) - depth]))
    own = ".".join(owns[:split])
    module = parsed["typeModule"]
    if path not in (own, f"{module}.{own}") and not can_name(package, path, own, module):
        return why
    known = package.extended.setdefault((record["file"], path), f"{module}.{own}")
    return None if known == f"{module}.{own}" else f"{why}, which is {known} elsewhere in the file"


def value_agreement(package, parsed, record, key):
    """Why the context `parsed` isn't that of code in the initial value or
    the attributes of the stored property or global `key` names (no record),
    or in a default value of the enum case it names.
    A lazy property's value is in its getter, a wrapped one's is that of the
    wrapper, `_<name>`, and a global's in `main.swift` is top-level code."""
    module, chain = key_chain(record, key)
    type_path, declaration = chain[-1]
    match = re.fullmatch(r"(?:static |class )?(?:let|var) (.*) (= <initializer>|<attributes>)", declaration)
    enum_case = re.fullmatch(r"case (.*) <default>", declaration)
    if match is None and enum_case is None:
        return f"no record {key}"
    if enum_case:
        names = bound_names([enum_case.group(1)])
    else:
        names = bound_names([match.group(1)] if match.group(2)[0] == "=" else split_top(match.group(1), ", "))
    if parsed["kind"] == "topLevel" and parsed["inClosure"] and len(chain) == 1 and not type_path:
        if not package.has_top_level_code(record):
            return f"top-level code is not the initializer of {', '.join(names) or '_'}"
        return module_agreement(package, parsed["module"], module)
    allowed = []
    if parsed["kind"] in ("member", "localMember"):
        if enum_case:
            allowed = [] if parsed["initial"] or parsed["accessor"] else names
        elif parsed["initial"]:
            allowed = names + [backing_name(name) for name in names]
        elif parsed["accessor"] == "getter":
            allowed = names
    if parsed.get("base") not in allowed:
        context = parsed.get("base") or parsed.get("text") or "top-level code"
        what = "a default value" if enum_case else "the initializer"
        return f"context {context} is not {what} of {', '.join(names) or '_'}"
    if len(chain) > 1:
        if parsed["kind"] != "localMember" or parsed["typePath"] != type_path:
            return f"type {parsed['typePath'] or '(none)'} is not the local type {type_path or '(none)'}"
        return outer_agreement(package, parsed["outer"], record, parent_key(record, key))
    if parsed["kind"] != "member":
        return f"local type {parsed['typePath']} is not {type_path or '(none)'}"
    if why := module_agreement(package, parsed["module"], module):
        return why
    return type_agreement(package, parsed, record, type_path)


def outer_agreement(package, outer, record, key):
    """Why `outer`, the node of the context around a local declaration,
    disagrees with `key`, which names what the record is nested in."""
    parsed = read_context(outer)
    owner = package.record_by_key.get(key)
    if owner is not None:
        return agreement(package, parsed, owner)
    why = value_agreement(package, parsed, record, key)
    if why and is_unrecorded(package, parsed, record["file"], key):
        return outer_agreement(package, parsed["outer"], record, key)
    return why


def local_agreement(package, parsed, record):
    """Why a local declaration, or a member of a local type, disagrees with
    `record`, which must be nested in the record of its context."""
    _, chain = key_chain(record, record["key"])
    what = "local " + (f"type {parsed['typePath']}'s " if parsed["kind"] == "localMember" else "") + parsed["base"]
    if len(chain) < 2:
        return f"{what} on a record that is not nested"
    type_path, declaration = chain[-1]
    if type_path != parsed.get("typePath", ""):
        return f"{what} is not in {type_path or 'the function itself'}"
    why = compare_member(parsed, parse_declaration(declaration), record["kind"])
    if why:
        return f"{what}: {why}"
    return outer_agreement(package, parsed["outer"], record, parent_key(record, record["key"]))


def is_unrecorded(package, parsed, file, key):
    """Whether `parsed`, in the declaration `key` names, is a local
    declaration that is no record: a local type's stored property's initial
    value, or an accessor nobody wrote (a lazy variable's getter), never an
    observer. A record of an accessor of that name is another scope's when
    it has an entry of its own."""
    if parsed["kind"] not in ("local", "localMember"):
        return False
    if parsed["initial"]:
        return True
    if parsed["accessor"] in (None, "willset", "didset"):
        return False
    for other in package.records_by_file[file]:
        if other["key"] in package.entered or not other["key"].startswith(key + " / "):
            continue
        # One in an `#if` branch that isn't compiled has no entry either.
        if parent_key(other, other["key"]) == key and " #if " not in other["key"][len(key):]:
            type_path, declaration = key_chain(other, other["key"])[1][-1]
            own = parse_declaration(declaration)
            if type_path == parsed.get("typePath", "") and compare_member(parsed, own, other["kind"]) is None:
                return False
    return True


def agreement(package, parsed, record):
    """Why `parsed` (a demangled context) disagrees with `record`; None
    when they agree."""
    module, chain = key_chain(record, record["key"])
    kind = parsed["kind"]
    if kind == "topLevel":
        if record["kind"] != "topLevel":
            return "top-level entry on a record that is not top-level code"
        return module_agreement(package, parsed["module"], module) if parsed["module"] is not None else None
    if kind == "unknown":
        return f"unknown context: {parsed['text'][:120]}"
    if parsed["accessor"] and record["key"] in package.containers and parsed["base"] == "subscript":
        return "an entry on a subscript whose accessors carry the coverage"
    if kind in ("local", "localMember"):
        why = None if parsed["initial"] else local_agreement(package, parsed, record)
        if (why or parsed["initial"]) and is_unrecorded(package, parsed, record["file"], record["key"]):
            # Its record is that of the declaration around it.
            around = agreement(package, read_context(parsed["outer"]), record)
            return around and (why or around)
        return why
    if parsed["initial"]:
        return f"initializer context: {parsed['base']}"
    if len(chain) > 1:
        return "a member entry on a nested record"
    if why := module_agreement(package, parsed["module"], module):
        return why
    why = type_agreement(package, parsed, record, record.get("typePath") or "")
    return why or compare_member(parsed, parse_declaration(chain[-1][1]), record["kind"])


# --------------------------------------------------------------------------
# The checks


def differing_fields(mine, theirs):
    """(name, mine, the scan's) of each field in which two entries differ,
    `None` for a field one lacks. Of a file's lines, and of any other list,
    only what differs."""
    found = []
    for name in sorted(set(mine) | set(theirs)):
        a, b = mine.get(name), theirs.get(name)
        if a == b:
            continue
        if name == "lines" and isinstance(a, list) and isinstance(b, list):
            la, lb = expand_runs(a), expand_runs(b)
            lines = sorted(line for line in set(la) | set(lb) if la.get(line) != lb.get(line))
            if lines:
                name += " (line: count, partly run)"
                a, b = ({line: of.get(line) for line in lines[:10]} for of in (la, lb))
        elif isinstance(a, list) and isinstance(b, list):
            only = [i for i in a if i not in b], [i for i in b if i not in a]
            a, b = only if any(only) else (a, b)
        found.append((name, a, b))
    return found


class Checker:
    def __init__(self, package, show_all):
        self.package = package
        self.limit = None if show_all else LIMIT
        self.failures = []
        self.current = ""

    def section(self, title):
        print(f"\n== {title}")
        self.current = title.split()[0]

    def result(self, name, ok, detail=""):
        print(f"{'PASS' if ok else 'FAIL'} {name}{': ' + detail if detail else ''}")
        if not ok:
            self.failures.append(f"{self.current} {name}")

    def listing(self, items):
        shown = items if self.limit is None else items[: self.limit]
        for item in shown:
            print(f"    {item}")
        if len(shown) < len(items):
            print(f"    … {len(items) - len(shown)} more (--all lists them)")

    # 1e
    def compare(self, mine, theirs):
        self.section("1e  reimplementation equals the scan's coverage report")
        for field in ("bundles", "dropped"):
            self.result(field, mine[field] == theirs.get(field), f"{mine[field]} / scan {theirs.get(field)}")

        def keyed(items, key):
            return {key(i): i for i in items}

        def repeated(own, other, key):
            """A line for each entry the scan lists more often than here."""
            expected, counts = Counter(map(key, own)), Counter(map(key, other))
            return [f"{k}: listed {count} times in the scan" for k, count in sorted(counts.items())
                    if count > max(expected[k], 1)]

        record_differences = repeated(mine["records"], theirs["records"], lambda r: r["key"])
        ours = keyed(mine["records"], lambda r: r["key"])
        scans = keyed(theirs["records"], lambda r: r["key"])
        for key in sorted(set(ours) | set(scans)):
            a, b = ours.get(key), scans.get(key)
            if a is None or b is None:
                record_differences.append(f"{key}: {'only in the scan' if a is None else 'missing from the scan'}")
                continue
            for field in ("lines", "regions", "testTargets", "reason"):
                if a.get(field) != b.get(field):
                    record_differences.append(f"{key}: {field} {a.get(field)} / scan {b.get(field)}")
        with_data = sum(1 for r in mine["records"] if r.get("lines") is not None)
        self.result("records", not record_differences,
                    f"{len(ours)} records, {with_data} with data, {len(record_differences)} differences")
        self.listing(record_differences)
        order = [r["key"] for r in theirs["records"]] == [r["key"] for r in mine["records"]]
        self.result("records order", order)

        # What the scan's version doesn't have isn't compared.
        for field, added in ADDED_FIELDS.items():
            older = {name for name, version in added.items() if version > self.package.schema}
            mine = {**mine, field: [{name: value for name, value in item.items() if name not in older}
                                    for item in mine[field]]}
        for field, key in (("attachments", lambda a: (a["attachedTo"], a["owner"])),
                           ("unmapped", lambda u: (u["file"], u["startLine"], u["startColumn"], u["name"])),
                           ("saturated", lambda s: (s["file"], s["line"])),
                           ("files", lambda f: f["file"])):
            ours = keyed(mine[field], key)
            scans = keyed(theirs.get(field, []), key)
            differences = repeated(mine[field], theirs.get(field, []), key)
            for item in sorted(set(ours) | set(scans)):
                a, b = ours.get(item), scans.get(item)
                if a is None or b is None:
                    differences.append(f"{item}: {a} / scan {b}")
                    continue
                differences += [f"{item}: {name} {own} / scan {other}"
                                for name, own, other in differing_fields(a, b)]
            same_order = [key(i) for i in theirs.get(field, [])] == [key(i) for i in mine[field]]
            self.result(field, same_order and not differences,
                        f"{len(ours)} / scan {len(scans)}, {len(differences)} differences"
                        + ("" if same_order or differences else ", order differs"))
            self.listing(differences)

    # 1f
    def started(self, mapping, counts, demangle, theirs):
        self.section("1f  the marks on what started programs ran equal the profiles no test bundle wrote")
        if self.package.schema < STARTED_SCHEMA:
            print(f"    not compared: scan schema {self.package.schema} has no marks")
            return
        functions = defaultdict(list)
        for function, _, key in mapping.placed:
            functions[key].append(function)
        marks = {r["key"]: r.get("inStartedPrograms") for r in theirs["records"]}
        odd = {key: mark for key, mark in marks.items() if mark not in (None, "ran")}
        differences = [f"{key}: the mark {mark!r} is no known one" for key, mark in odd.items()]
        with_entries = 0
        for key, entries in functions.items():
            with_entries += 1
            ran = any(entry_count(counts, function) > 0 for function in entries)
            if ran != (marks.get(key) == "ran"):
                differences.append(f"{key}: {'ran' if ran else 'not known to run'} / scan {marks.get(key)}")
        self.result("records with entries", not differences,
                    f"{with_entries} records, {len(counts)} functions ran, {len(differences)} differences")
        self.listing(sorted(differences))

        # By module and name, for the records with no entry.
        own = {name for entries in functions.values() for name in (function["name"] for function in entries)}
        said = demangle([name for name in counts if re.match(r"_?\$[sS]", name)])
        ran = defaultdict(set)
        for name, text in said.items():
            if name not in own:
                ran[self.started_name(text)].add(text)
        bare = {key: record for key, record in self.package.record_by_key.items() if key not in functions}
        unfounded, marked = [], set()
        for key, record in bare.items():
            place = (nfc(self.package.modules[record["module"]]), self.record_name(record))
            is_marked = marks.get(key) == "ran"
            if record["kind"] == "topLevel":
                files = [nfc(f"{root}/{record['file']}") for root in self.package.root_spellings]
                entries = [f"{place[0]}_main"] + [f"{file}{separator}{entry}" for file in files
                                                  for separator in ":;" for entry in ("main", ASYNC_MAIN)]
                entered = any(nfc(name) in entries for name in counts)
                if entered != is_marked:
                    unfounded.append(f"{key}: " + ("ran, but not marked" if entered else "no program ran its entry"))
                continue
            if not is_marked:
                continue
            marked.add(place)
            if place not in ran:
                unfounded.append(f"{key}: no program ran a function of that name")
        self.result("records with no entry", not unfounded, f"{len(bare)} records, "
                    f"{sum(marks.get(key) == 'ran' for key in bare)} marked, {len(unfounded)} unfounded")
        self.listing(sorted(unfounded))
        names = defaultdict(list)
        for key, record in bare.items():
            if "local" not in record["kind"] and " / func" not in key:
                names[(nfc(self.package.modules[record["module"]]), self.record_name(record))].append(key)
        missed, nameless = [], []
        modules = "|".join(re.escape(nfc(module)) for module in self.package.modules.values())
        own_local = re.compile(rf"^(?!.*closure #).*#.* in (?:static )?(?:\(extension in )?(?:{modules})[.)]")
        for place, texts in ran.items():
            line = f"{names.get(place)}: ran as {sorted(texts)[:3]}"
            if place in names and place not in marked:
                (nameless if any(self.has_c_name(bare[key]) for key in names[place]) else missed).append(line)
            elif place[0] is None and any(own_local.search(nfc(text)) for text in texts):
                nameless.append(f"local: {sorted(texts)[0]}")
        self.result("functions of those that ran", not missed, f"{len(missed)} without a marked record, "
                    f"{len(nameless)} SwiftStats can't mark, by their source")
        self.listing(sorted(missed) + sorted(nameless))

    def has_c_name(self, record):
        """Whether `record` may have a C or Objective-C name in the index,
        or one of its own: it says so, or its file names a class of
        Objective-C's. Read from the text, so it can be wrong."""
        source = self.package.source(record["file"])
        text = source.decode(errors="replace") if isinstance(source, bytes) else source
        start = record["range"]["start"]["line"]
        own = "\n".join(text.splitlines()[max(0, start - 2):record["range"]["end"]["line"]])
        return bool(re.search(r"@_cdecl|@cdecl|@objc|@_silgen_name|@IB", own)
                    or record["typePath"] and re.search(r"\bNS[A-Z]\w+|@objcMembers", text))

    @staticmethod
    def record_name(record):
        """`record`'s name with what tells an accessor from another."""
        accessor = re.search(r"\{ (\w+)", record["key"].rsplit("::", 1)[-1])
        if record["kind"] == "accessor" and accessor:
            return record["name"], accessor.group(1).lower().lstrip("_")
        if record["kind"] == "subscript":  # one with an accessor's record has no coverage: this is the getter
            return record["name"], "get"
        return record["name"], None

    @staticmethod
    def started_name(text):
        """(module, (name, accessor)) of a demangled function that isn't in
        another one, or (None, …) for one that is, or that is no record's."""
        nothing = (None, (text, None))
        text = re.sub(r"^(?:static |class |merged |async )+", "", text)
        extension = re.match(r"^\(extension in ([^)]+)\):", text)
        text = text[extension.end():] if extension else text
        if re.search(r"#\d+ | in \S*\.|expression of|default argument|^(?:protocol witness|reabstraction|thunk)", text):
            private = re.search(r"\((\S+) in _[0-9A-F]+\)", text)
            if private is None or re.search(r"#\d+ |expression of|default argument", text):
                return nothing
        text = re.sub(r"\((\S+) in _[0-9A-F]+\)", r"\1", text)
        module = extension.group(1) if extension else text.split(".", 1)[0]
        if re.search(r"\.__(?:de)?allocating_(?:de)?init", text) or text.endswith("deinit"):
            text = re.sub(r"__(?:de)?allocating_", "", text)
        accessor = re.match(r"^(.*)\.(getter|setter|didset|willset|read|modify|unsafeAddressor|modify2|read2)(?: :|$)", text)
        if accessor:
            kind = {"getter": "get", "setter": "set"}.get(accessor.group(2), accessor.group(2))
            return module, (accessor.group(1).split(".")[-1], kind)
        operator = re.match(r"^(?:.*\.)?(\S+) (?:infix|prefix|postfix)", text)
        if operator:
            return module, (operator.group(1), None)
        head = re.split(r"[(<]", re.sub(r"<[^()]*?>(?=\.)", "", text), maxsplit=1)[0]
        return module, (head.split(".")[-1].strip(), None)

    # 1a
    def lcov(self, mapping, scan_files):
        self.section("1a  per-line data equals llvm-cov's lcov DA lines")
        lcov = lcov_lines(self.package)
        scanned = {f["file"]: expand_runs(f["lines"]) for f in scan_files}
        differences = []
        total = covered = 0
        kept = {path: filename for filename, (kind, path, _, _) in mapping.classes.items() if kind == "kept"}
        for path in sorted(set(kept) | set(scanned)):
            da = lcov.get(kept.get(path), None)
            ours = {line: count for line, (count, _) in scanned.get(path, {}).items()}
            if da is None:
                differences.append(f"{path}: no lcov record" if path in scanned else f"{path}: not in the scan")
                continue
            total += len(da)
            covered += sum(1 for c in da.values() if c > 0)
            if da != ours:
                lines = sorted(l for l in set(da) | set(ours) if da.get(l) != ours.get(l))
                differences.append(f"{path}: {len(lines)} lines differ, first {[(l, da.get(l), ours.get(l)) for l in lines[:5]]}")
        self.result("lcov", not differences, f"{len(kept)} kept files, {total} lines, {covered} covered")
        self.listing(differences)
        return total

    # 1b
    def partition(self, mapping, scan):
        self.section("1b  mapped lines lie in record spans or in exactly one attachment")
        files = {f["file"]: expand_runs(f["lines"]) for f in scan["files"]}
        mapped = in_spans = 0
        for path, lines in files.items():
            spanned = set()
            for record in self.package.records_by_file[path]:
                spanned |= mapping.spans(record)
            mapped += len(lines)
            in_spans += sum(1 for line in lines if line in spanned)
        attached = {(a["attachedTo"], a["owner"]): a["lines"] for a in scan["attachments"]}
        attached_total = sum(t["total"] for t in attached.values())
        self.result("add up", in_spans + attached_total == mapped,
                    f"{mapped} mapped lines = {in_spans} in record spans + {attached_total} in attachments")
        differences = []
        for key in sorted(set(attached) | set(mapping.attachment_lines)):
            lines = mapping.attachment_lines.get(key, set())
            # A line this script attaches that the scan doesn't map is a
            # difference of its own, not a lookup error.
            present = sorted((path, line) for path, line in lines if line in files.get(path, {}))
            for path, line in sorted(set(lines) - set(present)):
                differences.append(f"{key}: ({path}, {line}) attached by the checker but not mapped in the scan")
            expected = tally(files[path][line][0] for path, line in present)
            if attached.get(key, {"covered": 0, "total": 0}) != expected:
                differences.append(f"{key}: scan {attached.get(key)} / mapped lines outside records {expected}")
        self.result("attachment lines", not differences, f"{len(attached)} attachments")
        self.listing(differences)
        outside = []
        for key, lines in sorted(mapping.lines_by_record.items()):
            record = self.package.record_by_key[key]
            unmapped_lines = sorted(l for l in lines if l not in files.get(record["file"], {}))
            if unmapped_lines:
                outside.append(f"{key}: lines {unmapped_lines[:10]} aren't mapped in the file")
        self.result("record lines are file lines", not outside,
                    f"{len(mapping.lines_by_record)} records with data")
        self.listing(outside)

    # 1c
    def report(self, mapping, scan):
        self.section("1c  llvm-cov report -show-functions agrees")
        kept = sorted(filename for filename, (kind, _, _, _) in mapping.classes.items() if kind == "kept")
        rows = {(mapping.classes[filename][1], name): row
                for (filename, name), row in report_rows(self.package, kept).items()}
        files = {key: self.package.record_by_key[key]["file"] for key in mapping.entries}
        entries = [(files[key], *entry) for key in mapping.entries for entry in mapping.entries[key]]
        anchor = []
        for file, name, _, _, regions in entries:
            row = rows.get((file, name))
            if row is None:
                anchor.append(f"{name}: no report row")
                continue
            lines = line_stats(build_segments(regions, lambda a, b: min(a + b, INT64_MAX)))
            code = [r for r in regions if r.kind == CODE]
            mine = (len(code), sum(1 for r in code if r.count == 0), len(lines),
                    sum(1 for count, _ in lines.values() if count == 0))
            if mine != row:
                anchor.append(f"{name}: (regions, missed, lines, missed) {mine} / llvm-cov {row}")
        self.result("per-function figures", not anchor, f"{len(entries)} mapped entries, {len(rows)} report rows")
        self.listing(anchor)

        scanned = {r["key"]: r for r in scan["records"]}
        single = parents = folded = 0
        differences = []
        adjusted = []
        for key, record_entries in sorted(mapping.entries.items()):
            record = self.package.record_by_key[key]
            of_entries = [rows.get((files[key], entry[0])) for entry in record_entries]
            if record["kind"] == "topLevel" or None in of_entries:
                continue
            item = scanned.get(key)
            if item is None:
                differences.append(f"{key}: the checker maps entries to it but the scan's coverage has no such record")
                continue
            regions = [r for e in record_entries for r in e[1]]
            unique = deduplicated(regions)
            duplicates = len(regions) - len(unique)
            covered_duplicates = sum(1 for r in regions if r.count > 0) - sum(1 for r in unique if r.count > 0)
            total = sum(row[0] for row in of_entries) - duplicates
            missed_covered = sum(row[0] - row[1] for row in of_entries) - covered_duplicates
            expected = {"covered": missed_covered, "total": total}
            if item.get("regions") != expected:
                differences.append(f"{key}: regions {item.get('regions')} / llvm-cov rows minus duplicates {expected}")
            if len(record_entries) > 1:
                folded += 1
                continue
            name = record_entries[0][0]
            row = of_entries[0]
            nested = mapping.nested_spans(record)
            lines = line_stats(build_segments(record_entries[0][3], lambda a, b: min(a + b, INT64_MAX)))
            starts = {r.start[0] for r in record_entries[0][1]}
            dropped = [l for l in lines if l not in starts and any(l in span for span in nested)]
            dropped_covered = sum(1 for l in dropped if lines[l][0] > 0)
            expected = {"covered": row[2] - row[3] - dropped_covered, "total": row[2] - len(dropped)}
            if nested:
                parents += 1
                if dropped:
                    adjusted.append(f"{key}: llvm-cov {row[2]} lines, {len(dropped)} given to nested records")
            else:
                single += 1
            if item.get("lines") != expected:
                differences.append(f"{key}: lines {item.get('lines')} / llvm-cov {expected}")
        self.result("records", not differences,
                    f"{single} single-entry records, {parents} parents of nested records, "
                    f"{folded} folded records (regions only)")
        self.listing(differences)
        if adjusted:
            print("    parents whose lines exclude nested records' lines:")
            self.listing(adjusted)

    # 1d
    def names(self, mapping, demangle):
        self.section("1d  demangled names agree with record keys")
        names = demangle(sorted({function["name"] for function, _, _ in mapping.placed}))
        trees = demangled_trees(self.package, list(names))
        self.package.entered = {
            key for function, _, key in mapping.placed if not is_closure(trees[function["name"]])}
        for tree in trees.values():
            self.package.add_nominal(named_types(tree) if tree is not None else ())
        exceptions = []
        for function, path, key in mapping.placed:
            parsed = entry_context(function["name"], trees[function["name"]])
            why = agreement(self.package, parsed, self.package.record_by_key[key])
            if why is not None:
                why = spelled(why)
                exceptions.append(f"{path}:{function['regions'][0][0]} {names[function['name']][:140]} -> {key}: {why}")
        exceptions.sort()
        renamed = sum(
            path.partition(".")[2] != own.partition(".")[2] and path != own.partition(".")[2]
            for (_, path), own in self.package.extended.items())
        self.result("names", not exceptions,
                    f"{len(mapping.placed) - len(exceptions)} of {len(mapping.placed)} mapped entries agree"
                    + (f"; type paths written with an alias or an Objective-C type's Swift name, compared only with "
                       f"the other entries of their file: {renamed}" if renamed else ""))
        self.listing(exceptions)

    # 2
    def unmapped(self, mapping, scan):
        self.section("2   unmapped entries listed; in-body regions mapped")
        placed = sum(len(e[1]) for k in mapping.entries for e in mapping.entries[k])
        in_kept = [u for u in mapping.unmapped if u["file"] in self.package.parsed]
        names = {u["name"] for u in in_kept}
        unmapped_regions = 0
        for function in self.package.export["functions"]:
            if function["name"] in names and mapping.classes[function["filenames"][0]][0] == "kept":
                unmapped_regions += sum(1 for r in function["regions"] if r[7] == CODE)
        attached_regions = sum(1 for f, _ in mapping.attached_entries for r in f["regions"] if r[7] == CODE)
        unscanned = [u for u in mapping.unmapped if u not in in_kept]
        denominator = placed + unmapped_regions
        share = placed / denominator if denominator else 1.0
        self.result("listed", len(scan["unmapped"]) == len(mapping.unmapped),
                    f"{len(scan['unmapped'])} listed: {len(in_kept)} in kept files, {len(unscanned)} in unscanned files")
        by_reason = defaultdict(int)
        for item in mapping.unmapped:
            by_reason[item["reason"]] += 1
        if by_reason:
            print(f"    by reason: {dict(sorted(by_reason.items()))}")
        self.result("in-body share", share >= 0.95,
                    f"{placed} of {denominator} code regions mapped to records ({share:.2%}); "
                    f"{len(mapping.attached_entries)} entries ({attached_regions} regions) attached, counted apart")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("package")
    parser.add_argument("scan")
    parser.add_argument("--tools", help="a directory holding llvm-cov, llvm-profdata and swift")
    parser.add_argument("--build", help="the coverage build directory (default <package>/" + BUILD_DIRECTORY + ")")
    parser.add_argument("--probe", help="the coupling-probe binary (default: one built from Scripts/coupling-probe "
                                        "in the temporary folder)")
    parser.add_argument("--all", action="store_true", help="list every difference")
    parser.add_argument("--dump", help="write the reimplementation's coverage report here")
    arguments = parser.parse_args()
    if arguments.probe and not os.access(arguments.probe, os.X_OK):
        fail(f"--probe {arguments.probe} is no program that can be run")
    tools = None
    if arguments.tools:
        tools = {name: os.path.join(arguments.tools, name) for name in ("llvm-cov", "llvm-profdata", "swift")}
    package = Package(arguments.package, arguments.scan, arguments.build, tools)
    demangle = demangler(package)
    mapping = Mapping(package, demangle)
    mine = mapping.report(profiles_by_bundle(package))
    if any(package.schema >= version for added in ADDED_FIELDS.values() for version in added.values()):
        tests = {target["name"] for target in package.scan["targets"] if target["isTest"]}
        files = sorted(set(mapping.file_lines) | {f["path"] for f in package.scan["files"] if f["module"] not in tests})
        mapping.add_marks(mine, read_spans(os.path.abspath(arguments.probe or build_probe()), package, files))
    if arguments.dump:
        with open(arguments.dump, "w") as handle:
            json.dump(mine, handle, indent=1, sort_keys=True)
    scan = package.coverage
    checker = Checker(package, arguments.all)
    print(f"package {package.real_root}: {len(package.bundles)} bundles, "
          f"{len(package.export['functions'])} export entries, {len(package.export['files'])} export files")
    checker.lcov(mapping, scan["files"])
    checker.partition(mapping, scan)
    checker.report(mapping, scan)
    checker.names(mapping, demangle)
    checker.compare(mine, scan)
    checker.started(mapping, started_programs(package), demangle, scan)
    checker.unmapped(mapping, scan)
    print()
    if checker.failures:
        print(f"FAILED: {', '.join(checker.failures)}")
        return 1
    print("all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
