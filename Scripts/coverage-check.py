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
      exactly the scan JSON's `coverage`: records, attachments, unmapped
      entries, dropped files, bundles, saturation and per-file lines.
  2   unmapped entries are listed, and at least 95% of the code regions of
      kept files' entries that fall inside records are mapped; attached
      entries and entries of unscanned files are counted separately.

The reimplementation follows the design's words and llvm's own algorithms
(SegmentBuilder and LineCoverageIterator in CoverageMapping.cpp), not
SwiftStats' Swift code. One input is approximate: a file with top-level code
needs its top-level statement lines, which this script finds with a small
tokenizer (`statement_lines`); no other file needs them.

Usage:
    Scripts/coverage-check.py <package-dir> <scan.json> [--tools <bin dir>]
                              [--build <coverage build dir>] [--all]
                              [--dump <path>]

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
reimplementation's coverage report as JSON.

Exit status is 0 when every check passes, 1 when one fails, 2 on bad input.
"""

import argparse
import glob
import json
import os
import re
import subprocess
import sys
import unicodedata
from collections import defaultdict

INT64_MAX = 2**63 - 1
BUILD_DIRECTORY = ".swiftstats/coverage-build"
CODE, EXPANSION, SKIPPED, GAP = 0, 1, 2, 3
LIMIT = 20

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


def clamp(count):
    """A count as Int64: anything above Int64.max is saturated."""
    return min(int(count), INT64_MAX)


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
            self.scan = json.load(handle)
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
        self.modules = self.find_modules()
        self.bundles = self.find_bundles()

        self.records = [r for r in self.scan["records"] if r["role"] == "production"]
        self.records_by_file = defaultdict(list)
        for record in self.records:
            self.records_by_file[record["file"]].append(record)
        self.record_by_key = {r["key"]: r for r in self.records}
        self.types_by_file = defaultdict(list)
        for record in self.scan.get("types", []):
            self.types_by_file[record["file"]].append(record)
        self.parsed = {f["path"] for f in self.scan["files"]}
        configuration = self.scan.get("configuration", {})
        self.excluded_files = set(configuration.get("excludedFiles", []))
        self.excluded_globs = [glob_regex(p) for p in configuration.get("excluded", [])]
        self.targets = sorted(
            ((self.directory(t["path"]), t) for t in self.scan["targets"]),
            key=lambda pair: (-len(pair[0]), pair[0]),
        )
        self.root_spellings = self.spellings(self.root)
        self.build_spellings = sorted(
            {spelling + "/" + BUILD_DIRECTORY for spelling in self.root_spellings}
            | set(self.spellings(self.build)),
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
                text = re.sub(r"//[^\n]*|/\*.*?\*/", " ", self.source(file), flags=re.DOTALL)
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
        """{target name: module name}, as SwiftPM describes the package."""
        described = json.loads(run([self.tools["swift"], "package", "--scratch-path", self.build,
                                    "describe", "--type", "json"], cwd=self.root))
        found = {target["name"]: target["c99name"] for target in described["targets"]}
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
                found.setdefault(name, os.path.realpath(executable))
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
            with open(os.path.join(self.root, path), encoding="utf-8", errors="replace") as handle:
                self.sources[path] = handle.read()
        return self.sources[path]

    def statement_lines(self, path):
        if path not in self.statement_cache:
            self.statement_cache[path] = statement_lines(self.source(path))
        return self.statement_cache[path]

    def type_owner(self, record):
        """How an attachment names a type: `<module>::<name>`, plus
        ` @ <file>` for a file-scoped type."""
        owner = f"{record['module']}::{record['name']}"
        if record.get("isLocal"):
            return owner
        path = record["file"]
        if path not in self.scoped_cache:
            self.scoped_cache[path] = file_scoped_paths(self.types_by_file[path], self.source(path))
        return owner + " @ " + path if is_file_scoped(record["name"], self.scoped_cache[path]) else owner

    def relative(self, path, spellings):
        for spelling in spellings:
            prefix = spelling.rstrip("/") + "/"
            if path.startswith(prefix):
                return path[len(prefix):]
        return None

    def classify(self, filename):
        """(class, relative path, module, reason) of an export file."""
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
        excluded = path in self.excluded_files or any(g.match(path) for g in self.excluded_globs)
        return ("unmapped", path, target["name"], "excluded" if excluded else "not parsed")


# --------------------------------------------------------------------------
# The mapping, reimplemented from the design (section 2)


def position(point):
    return (point["line"], point["column"])


def record_range(record):
    return position(record["range"]["start"]), position(record["range"]["end"])


class Mapping:
    """Entries placed on records, types and files, and the figures."""

    def __init__(self, package, demangle):
        self.package = package
        self.demangle = demangle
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
        expansion = len(function["filenames"]) > 1 or any(
            r.file_id != 0 or r.expanded_id != 0 or r.kind == EXPANSION for r in regions
        )
        code = [r for r in regions if r.kind == CODE]
        if expansion or not code:
            self.unmapped.append(self.unmapped_entry(function, path, EXPANSION_REASON if expansion else NO_CODE))
            return
        records = self.package.records_by_file[path]
        top_level = next((r for r in records if r["kind"] == "topLevel"), None)
        if top_level is not None and function["name"] in (f"{self.package.modules[module]}_main", "main", ASYNC_MAIN):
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
        holding_types = []
        for record in self.package.types_by_file[path]:
            start, end = record_range(record)
            if start <= anchor <= end:
                holding_types.append(record)
        if holding_types:
            record = min(holding_types, key=lambda r: (_negated(record_range(r)[0]), record_range(r)[1], nfc_bytes(r["name"])))
            key = ("type", self.package.type_owner(record))
        else:
            key = ("file", path)
        self.attached_regions[key][path] += code
        self.attached_entries.append((function, path))

    # ---- figures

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


def nfc_bytes(text):
    """`text` in NFC by its UTF-8 bytes: the scan's order for keys, owners, paths and names (`NFC.precedes`)."""
    return unicodedata.normalize("NFC", text).encode("utf-8")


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
    prefixes = {bundle: mangled_module(package, package.modules.get(bundle, bundle)) for bundle in package.bundles}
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
                cache[name] = text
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
        node = Node(match.group(2), (match.group(3) or "").replace("\u00a0", " "))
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
    r"(?:(?:func|let|var) |(?:init|subscript)[?!(<]|deinit$|<(?:attributes|top-level code)>))"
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


def module_agreement(module, target):
    """Why `module` isn't the module SwiftPM builds `target` as; None when it
    is. SwiftPM puts `_` for a leading digit and for each scalar that can't be
    in a C99 identifier (`my-lib` is `my_lib`). Which non-ASCII ones can is a
    long table, so each of those may be itself or `_` here."""
    pattern = re.sub(
        "[^A-Za-z0-9_]", lambda match: "_" if match.group(0).isascii() else f"[_{match.group(0)}]",
        re.sub("^[0-9]", "_", target),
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
    the attributes of the stored property or global `key` names (no record).
    A lazy property's value is in its getter, a wrapped one's is that of the
    wrapper, `_<name>`, and a global's in `main.swift` is top-level code."""
    module, chain = key_chain(record, key)
    type_path, declaration = chain[-1]
    match = re.fullmatch(r"(?:static |class )?(?:let|var) (.*) (= <initializer>|<attributes>)", declaration)
    if match is None:
        return f"no record {key}"
    names = bound_names([match.group(1)] if match.group(2)[0] == "=" else split_top(match.group(1), ", "))
    if parsed["kind"] == "topLevel" and parsed["inClosure"] and len(chain) == 1 and not type_path:
        if not package.has_top_level_code(record):
            return f"top-level code is not the initializer of {', '.join(names) or '_'}"
        return module_agreement(parsed["module"], module)
    allowed = []
    if parsed["kind"] in ("member", "localMember"):
        if parsed["initial"]:
            allowed = names + [backing_name(name) for name in names]
        elif parsed["accessor"] == "getter":
            allowed = names
    if parsed.get("base") not in allowed:
        context = parsed.get("base") or parsed.get("text") or "top-level code"
        return f"context {context} is not the initializer of {', '.join(names) or '_'}"
    if len(chain) > 1:
        if parsed["kind"] != "localMember" or parsed["typePath"] != type_path:
            return f"type {parsed['typePath'] or '(none)'} is not the local type {type_path or '(none)'}"
        return outer_agreement(package, parsed["outer"], record, parent_key(record, key))
    if parsed["kind"] != "member":
        return f"local type {parsed['typePath']} is not {type_path or '(none)'}"
    if why := module_agreement(parsed["module"], module):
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
        return module_agreement(parsed["module"], module) if parsed["module"] is not None else None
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
    if why := module_agreement(parsed["module"], module):
        return why
    why = type_agreement(package, parsed, record, record.get("typePath") or "")
    return why or compare_member(parsed, parse_declaration(chain[-1][1]), record["kind"])


# --------------------------------------------------------------------------
# The checks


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

        record_differences = []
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

        for field, key in (("attachments", lambda a: (a["attachedTo"], a["owner"])),
                           ("unmapped", lambda u: (u["file"], u["startLine"], u["startColumn"], u["name"])),
                           ("saturated", lambda s: (s["file"], s["line"])),
                           ("files", lambda f: f["file"])):
            ours = keyed(mine[field], key)
            scans = keyed(theirs.get(field, []), key)
            differences = []
            for item in sorted(set(ours) | set(scans)):
                a, b = ours.get(item), scans.get(item)
                if a != b:
                    if field == "files" and a is not None and b is not None:
                        la, lb = expand_runs(a["lines"]), expand_runs(b["lines"])
                        lines = sorted(l for l in set(la) | set(lb) if la.get(l) != lb.get(l))
                        detail = f"lines differ at {lines[:10]}" if lines else f"skipped {a['skipped']} / scan {b['skipped']}"
                        differences.append(f"{item}: {detail}")
                    else:
                        differences.append(f"{item}: {a} / scan {b}")
            same_order = [key(i) for i in theirs.get(field, [])] == [key(i) for i in mine[field]]
            self.result(field, not differences, f"{len(ours)} / scan {len(scans)}, {len(differences)} differences"
                        + ("" if same_order or differences else ", order differs"))
            self.listing(differences)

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
    parser.add_argument("--all", action="store_true", help="list every difference")
    parser.add_argument("--dump", help="write the reimplementation's coverage report here")
    arguments = parser.parse_args()
    tools = None
    if arguments.tools:
        tools = {name: os.path.join(arguments.tools, name) for name in ("llvm-cov", "llvm-profdata", "swift")}
    package = Package(arguments.package, arguments.scan, arguments.build, tools)
    demangle = demangler(package)
    mapping = Mapping(package, demangle)
    mine = mapping.report(profiles_by_bundle(package))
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
    checker.unmapped(mapping, scan)
    print()
    if checker.failures:
        print(f"FAILED: {', '.join(checker.failures)}")
        return 1
    print("all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
