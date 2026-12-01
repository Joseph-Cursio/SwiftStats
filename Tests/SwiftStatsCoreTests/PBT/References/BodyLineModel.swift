//
//  BodyLineModel.swift
//  SwiftStatsCoreTests
//
//  The body lines P4.8 checks `HistoryParser` against, written from its
//  doc comments and the PRD's similar-body rule ("bodies of three lines or
//  more"), not from the code that hashes them: a record's body lines are
//  its inner lines (its first and last lines aside), each trimmed with its
//  runs of whitespace collapsed, blank lines and line comments left out,
//  each text once; a record has them only when it has at least three. The
//  lines are the file's own, as the generator splits its bytes at each LF
//  (`EndingCase.lines`), and the spans are each row's, which the collector
//  gives (P4.1 to P4.5 are about those). The model gives each key's texts,
//  not their hashes, so P4.8 compares how many hashes each key has, and
//  how many distinct hashes the file has, with how many texts: a hash that
//  merged two texts, or split one, shows. The fixtures hold no line of a
//  block comment, which the doc's "comment-only" would also cover.
//

@testable import SwiftStatsCore

/// The body lines a file's records should have, as texts.
enum BodyLineModel {
    /// The fewest distinct texts a body has for it to have body lines:
    /// the PRD's "three lines or more", written here rather than read
    /// from `HistoryParser`.
    static let fewestLines = 3
    /// What starts a line comment.
    static let lineComment = "//"

    /// The texts of the body lines of each row of `rows` that has them, by
    /// key: the row's inner lines among `lines` (the file's lines, from 1),
    /// trimmed, whitespace runs collapsed to one space, blank lines and
    /// lines whose first word starts a line comment left out, when at least
    /// `fewestLines` distinct texts remain.
    static func texts(of rows: [FunctionRow], lines: [[UInt8]]) -> [String: Set<String>] {
        var texts: [String: Set<String>] = [:]
        for row in rows {
            let kept = Set(inner(of: row, lines: lines).compactMap { index in normalized(lines[index]) })
            if kept.count >= fewestLines {
                texts[row.key] = kept
            }
        }
        return texts
    }

    /// The indices in `lines` (the file's lines, from 1) of `row`'s inner
    /// lines, its first and last lines aside.
    static func inner(of row: FunctionRow, lines: [[UInt8]]) -> Range<Int> {
        row.startLine..<max(row.startLine, min(row.endLine - 1, lines.count))
    }

    /// Whether `line`'s first word starts a line comment.
    static func isLineComment(_ line: [UInt8]) -> Bool {
        words(of: line).first?.hasPrefix(lineComment) ?? false
    }

    /// The words of `line`, split at whitespace runs.
    static func words(of line: [UInt8]) -> [Substring] {
        (String(bytes: line, encoding: .utf8) ?? "").split(whereSeparator: \.isWhitespace)
    }

    /// `line` trimmed, its whitespace runs collapsed to one space; nil when
    /// it is blank (or not UTF-8, which no fixture line is) or its first
    /// word starts a line comment.
    static func normalized(_ line: [UInt8]) -> String? {
        let words = words(of: line)
        guard words.isEmpty == false, isLineComment(line) == false else {
            return nil
        }
        return words.joined(separator: " ")
    }
}
