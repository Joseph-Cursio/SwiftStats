//
//  MarkdownEscapingTests.swift
//  SwiftStatsCoreTests
//
//  How the Markdown reports write code spans and table cells (design B13,
//  decided U15). A code span is fenced with one more backtick than the
//  longest run in its text, and padded when CommonMark would otherwise
//  join a backtick to the fence or strip a space, so it reads back as its
//  text. A table cell escapes each pipe as `\|` and nothing else, so GFM's
//  table step splits the row into the right cells and gives each back as
//  written. Both are read back here by small readers written from the
//  specs: CommonMark 0.31's code spans (§6.1) and GFM 0.29's tables
//  extension (§4.10), whose `\|` rule is taken as cmark-gfm applies it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Markdown escaping")
struct MarkdownEscapingTests {
    /// The text of `written` when it is exactly one code span, as
    /// CommonMark 0.31 §6.1 reads it: a run of backticks opens it, the
    /// next run of the same length closes it, and one space is stripped
    /// from each side of text that begins and ends with a space and isn't
    /// all spaces. Nil when `written` isn't one span from end to end.
    private static func codeSpanText(_ written: String) -> String? {
        let scalars = Array(written.unicodeScalars)
        let fence = scalars.prefix { $0 == "`" }.count
        guard fence > 0 else {
            return nil
        }
        var index = fence
        while index < scalars.count {
            guard scalars[index] == "`" else {
                index += 1
                continue
            }
            let start = index
            while index < scalars.count, scalars[index] == "`" {
                index += 1
            }
            guard index - start == fence else {
                continue
            }
            guard index == scalars.count else {
                return nil
            }
            var content = scalars[fence..<start]
            if content.first == " ", content.last == " ", content.contains(where: { $0 != " " }) {
                content = content.dropFirst().dropLast()
            }
            var text = ""
            text.unicodeScalars.append(contentsOf: content)
            return text
        }
        return nil
    }

    /// The cells of a GFM table row as the tables extension's table step
    /// reads them (GFM 0.29 §4.10): leading and trailing pipes are
    /// optional, cells are split at pipes and trimmed, and `\|` is a pipe
    /// inside a cell. As in cmark-gfm, `\|` is that pipe whatever comes
    /// before the backslash, and only that backslash is dropped before the
    /// cell is read; backslashes aren't escaped at this step.
    private static func tableCells(_ row: String) -> [String] {
        var scalars = Array(row.trimmingCharacters(in: .whitespaces).unicodeScalars)
        if scalars.first == "|" {
            scalars.removeFirst()
        }
        if scalars.last == "|", scalars.dropLast().last != "\\" {
            scalars.removeLast()
        }
        var cells: [String] = []
        var cell = ""
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == "\\", index + 1 < scalars.count, scalars[index + 1] == "|" {
                cell.unicodeScalars.append("|")
                index += 2
                continue
            }
            if scalar == "|" {
                cells.append(cell.trimmingCharacters(in: .whitespaces))
                cell = ""
            } else {
                cell.unicodeScalars.append(scalar)
            }
            index += 1
        }
        cells.append(cell.trimmingCharacters(in: .whitespaces))
        return cells
    }

    @Test(
        """
        a code span is fenced with one more backtick than the longest run in its text, padded when the text \
        begins or ends with a backtick or begins and ends with a space and isn't all spaces, and reads back as \
        its text
        """,
        arguments: [
            ("Cfg::func run()", "`Cfg::func run()`"),
            ("Cfg::func `default`() -> Int", "``Cfg::func `default`() -> Int``"),
            ("`default`", "`` `default` ``"),
            ("a``b", "```a``b```"),
            ("x`", "`` x` ``"),
            (" a ", "`  a  `"),
            ("  ", "`  `"),
            ("a|b\\c", "`a|b\\c`"),
            ("`\u{301}x", "`` `\u{301}x ``")
        ]
    )
    func codeSpan(text: String, written: String) {
        #expect(MarkdownCode.span(text) == written)
        #expect(Self.codeSpanText(written) == text)
    }

    @Test("empty text can't be a code span, and prints as two backticks")
    func emptyCodeSpan() {
        #expect(MarkdownCode.span("") == "``")
        #expect(Self.codeSpanText("``") == nil)
    }

    @Test(
        "each line of text that others wrote is one code span that reads back as the line, and an empty line is none",
        arguments: [
            ("cannot convert Array<Int> to *value*", ["`cannot convert Array<Int> to *value*`"]),
            ("see `log`\n\n[a](b) <!-- c", ["`` see `log` ``", "`[a](b) <!-- c`"]),
            ("one\r\ntwo", ["`one`", "`two`"]),
            ("", [])
        ]
    )
    func linesOfText(text: String, spans: [String]) {
        let written = MarkdownCode.lines(text)

        #expect(written == spans.joined(separator: "\n"))
        #expect(spans.compactMap(Self.codeSpanText)
            == text.split(whereSeparator: \.isNewline).map(String.init))
    }

    @Test("a record whose key holds an escaped identifier is named in one code span")
    func escapedIdentifierKey() throws {
        let shown = MarkdownSignals.display("Lib::Cfg::func `default`() -> Int", file: "Sources/Lib/Cfg.swift", line: 3)

        #expect(shown == "``Cfg::func `default`() -> Int`` (Sources/Lib/Cfg.swift:3)")
        let span = try #require(shown.components(separatedBy: " (").first)
        #expect(Self.codeSpanText(span) == "Cfg::func `default`() -> Int")
    }

    @Test("""
        a cell escapes each pipe and nothing else, so GFM splits the row into its cells and gives each back as \
        written, a backslash before a pipe and a code span included
        """)
    func tableCellsReadBack() throws {
        let cells = ["a\\|b", "a|b", "||", MarkdownCode.span("a\\|b"), "a\\\\|b"]
        let table = MarkdownTable(header: ["One", "Two", "Three", "Four", "Five"], rows: [cells])
        let lines = table.lines(empty: "")

        #expect(lines == [
            "| One | Two | Three | Four | Five |",
            "| --- | --- | --- | --- | --- |",
            "| a\\\\|b | a\\|b | \\|\\| | `a\\\\|b` | a\\\\\\|b |"
        ])
        #expect(Self.tableCells(lines[0]).count == cells.count)
        let row = try #require(lines.last)
        #expect(Self.tableCells(row) == cells)
        #expect(Self.codeSpanText(Self.tableCells(row)[3]) == "a\\|b")
    }
}
