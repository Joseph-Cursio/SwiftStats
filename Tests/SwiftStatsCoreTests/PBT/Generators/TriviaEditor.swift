//
//  TriviaEditor.swift
//  SwiftStatsCoreTests
//
//  Applies a list of trivia edits to a corpus file's bytes, all at once:
//  every insertion is placed by an offset in the original bytes, so no
//  edit moves another; insertions at one offset keep the edits' order, and
//  a CR that turns an LF into CR LF goes after them, next to its LF. A
//  byte order mark is toggled once however many edits ask for it, and a
//  line already ending in CR LF is left alone. Line feeds the edits insert
//  stay LF. It also says where an edit lands in a file, for a report.
//

@testable import SwiftStatsCore

/// Applies trivia edits to a file's bytes.
enum TriviaEditor {
    /// The space byte.
    static let space = UInt8(ascii: " ")
    /// The tab byte.
    static let tab = UInt8(ascii: "\t")

    /// `source`'s bytes with every edit of `edits` applied.
    static func edited(_ source: CorpusSource, by edits: [TriviaEdit]) -> [UInt8] {
        var insertions: [Int: [UInt8]] = [:]
        var feedsToTurn = Set<Int>()
        for edit in edits {
            for (offset, inserted) in placements(of: edit, in: source) {
                insertions[offset, default: []] += inserted
            }
            feedsToTurn.formUnion(feeds(turnedBy: edit, in: source))
        }
        var result: [UInt8] = []
        result.reserveCapacity(source.bytes.count + insertions.values.map(\.count).reduce(0, +) + feedsToTurn.count)
        for (offset, byte) in source.bytes.enumerated() {
            result += insertions[offset] ?? []
            if feedsToTurn.contains(offset) {
                result.append(CorpusSource.carriageReturn)
            }
            result.append(byte)
        }
        result += insertions[source.bytes.count] ?? []
        guard edits.contains(where: { $0.kind == .byteOrderMark }) else {
            return result
        }
        if source.markLength > 0 {
            return Array(result.dropFirst(source.markLength))
        }
        return ParsedFileHarness.byteOrderMarkBytes + result
    }

    /// The indices of the tokens of `source` that `edit` is placed among:
    /// for an in-line edit, those its aim names, falling back to the next
    /// wider set when the file has none (empty means every token).
    static func pool(of edit: TriviaEdit, in source: CorpusSource) -> [Int] {
        guard edit.isInLine else {
            return []
        }
        switch edit.aim {
        case .anywhere:
            return []

        case .keyPart:
            return source.keyTokens

        case .header:
            return source.headerTokens.isEmpty ? source.keyTokens : source.headerTokens
        }
    }

    /// The index of the token of `source` that `edit` is placed by: its
    /// drawn index taken modulo the count of the tokens it is placed among.
    static func tokenIndex(of edit: TriviaEdit, in source: CorpusSource) -> Int {
        let pool = pool(of: edit, in: source)
        return pool.isEmpty ? edit.token % source.tokenStarts.count : pool[edit.token % pool.count]
    }

    /// The offset of the token `edit` is placed by, in `source`, and the
    /// index of its line.
    static func anchor(of edit: TriviaEdit, in source: CorpusSource) -> (token: Int, line: Int) {
        let token = source.tokenStarts[tokenIndex(of: edit, in: source)]
        return (token, source.lineIndex(at: token))
    }

    /// What `edit` does to `source`, and where, for a report: the token it
    /// is placed by as its index in the file and its line and column, the
    /// lines it covers numbered from 1, and whether a byte order mark is
    /// added or removed.
    static func description(of edit: TriviaEdit, in source: CorpusSource) -> String {
        let (token, line) = anchor(of: edit, in: source)
        let position = source.position(of: token)
        let place = "token \(tokenIndex(of: edit, in: source)) (\(position.line):\(position.column))"
        let covered = coveredLines(of: edit, in: source)
        let lines = covered.count > 1 ? "lines \(covered.lowerBound + 1)-\(covered.upperBound)" : "line \(line + 1)"
        switch edit.kind {
        case .blankLines:
            return "\(edit.amount) blank lines above line \(line + 1)"

        case .blockComment:
            return "\(edit.blockComment.debugDescription) before \(place)"

        case .byteOrderMark:
            return source.markLength > 0 ? "byte order mark removed" : "byte order mark added"

        case .crlfFile:
            return "every line in CR LF"

        case .crlfLines:
            return "\(lines) in CR LF"

        case .indent:
            return "\(edit.amount) spaces indenting \(lines)"

        case .lineBreak:
            return "line break before \(place)"

        case .lineComment:
            return "\(edit.lineComment.debugDescription) ending line \(line + 1)"

        case .spaces:
            return "\(edit.amount) spaces before \(place)"

        case .tabs:
            return "\(edit.amount) tabs before \(place)"
        }
    }

    /// The indices of the lines of `source` that `edit` covers, from its
    /// token's line: `span` of them, or as many as the file has left.
    static func coveredLines(of edit: TriviaEdit, in source: CorpusSource) -> Range<Int> {
        let line = anchor(of: edit, in: source).line
        return line..<min(line + edit.span, source.lineStarts.count)
    }

    /// What `edit` inserts into `source`, and at which offsets; nothing for
    /// a CR LF edit or a byte order mark.
    static func placements(of edit: TriviaEdit, in source: CorpusSource) -> [(Int, [UInt8])] {
        let (token, line) = anchor(of: edit, in: source)
        switch edit.kind {
        case .blankLines:
            return [(source.lineStarts[line], Array(repeating: CorpusSource.lineFeed, count: edit.amount))]

        case .blockComment:
            return [(token, Array(edit.blockComment.utf8))]

        case .byteOrderMark, .crlfFile, .crlfLines:
            return []

        case .indent:
            let spaces = Array(repeating: space, count: edit.amount)
            return coveredLines(of: edit, in: source).map { (source.lineStarts[$0], spaces) }

        case .lineBreak:
            return [(token, [CorpusSource.lineFeed])]

        case .lineComment:
            return [(source.lineEnds[line], Array(edit.lineComment.utf8))]

        case .spaces:
            return [(token, Array(repeating: space, count: edit.amount))]

        case .tabs:
            return [(token, Array(repeating: tab, count: edit.amount))]
        }
    }

    /// The offsets of the LFs `edit` turns into CR LF in `source`.
    static func feeds(turnedBy edit: TriviaEdit, in source: CorpusSource) -> [Int] {
        switch edit.kind {
        case .crlfFile:
            return feeds(of: source, lines: source.lineStarts.indices)

        case .crlfLines:
            return feeds(of: source, lines: coveredLines(of: edit, in: source))

        default:
            return []
        }
    }

    /// The offsets of the LFs that end `lines` of `source` alone, without a
    /// CR before them.
    static func feeds(of source: CorpusSource, lines: some Sequence<Int>) -> [Int] {
        lines.compactMap { line in
            let end = source.lineEnds[line]
            return end < source.bytes.count && source.bytes[end] == CorpusSource.lineFeed ? end : nil
        }
    }
}
