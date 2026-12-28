//
//  HistoryParser.swift
//  SwiftStatsCore
//
//  Parses past versions of a package's Swift files into function records,
//  with the same collector and key rules as a scan, so a family's key at the
//  analysed commit is the scan's key, but for one that several files share:
//  each file is parsed alone, so its key doesn't name the file as the scan's
//  does (`KeyCollisions.keysInFile`). Files are parsed in parallel.
//

import Foundation
import SwiftSyntax

/// Parses file versions.
enum HistoryParser {
    /// The words of a line such as `} else {` or `return nil`, which says
    /// nothing of which place in a function it is.
    private static let commonWords: Set<String> = [
        "break", "catch", "continue", "default", "defer", "do", "else", "fallthrough", "false", "nil", "repeat",
        "return", "true", "try"
    ]
    /// Bodies shorter than this many normalised lines carry no line hashes.
    static let minimumSimilarLines = 3
    /// The fewest lines a function spans for it to have an inner body.
    private static let minimumBodySpan = 2
    /// FNV-1a's 64-bit offset basis.
    private static let hashOffsetBasis: UInt64 = 0xcbf2_9ce4_8422_2325
    /// FNV-1a's 64-bit prime.
    private static let hashPrime: UInt64 = 0x0000_0100_0000_01b3

    /// `source` at `path` in `module`, parsed as a scan parses it.
    static func parse(_ source: String, path: String, module: String, isTest: Bool) -> HistoryFile {
        let tree = SourceDecoding.parse(source)
        let context = FileContext(
            module: module,
            file: path,
            isTestTarget: isTest,
            testCaseClasses: [],
            converter: SourceLocationConverter(fileName: path, tree: tree),
            firstLineColumnOffset: 0
        )
        let records = KeyCollisions.resolve(FunctionCollector.collect(tree, context: context)).records
        let sourceLines = sourceLines(of: source)
        return HistoryFile(
            rows: records.map { FunctionRow($0, snapshotId: 0) },
            lines: bodyLines(of: records, sourceLines: sourceLines),
            fileLines: sourceLines.map(lineHash)
        )
    }

    /// The lines of `source`, split on Unicode scalars where the parser's
    /// line numbers end them, which number every record's range: at each
    /// LF, and at each CR not followed by an LF. A CR LF pair is one
    /// `Character`, so splitting on `Character("\n")` would leave a CRLF
    /// file one line long, and its bodies no line hashes (design B6,
    /// decision U9); a lone CR (old Mac line ends, or one stray CR) that
    /// ended no line here would put every body below it on its
    /// neighbours' lines. A CRLF line keeps its CR, which is whitespace,
    /// so it hashes as its LF copy; a lone CR is left out, as an LF is.
    private static func sourceLines(of source: String) -> [Substring] {
        let scalars = source.unicodeScalars
        var lines: [Substring] = []
        var start = scalars.startIndex
        var index = start
        while index < scalars.endIndex {
            let next = scalars.index(after: index)
            let endsLine = scalars[index] == "\n"
                || (scalars[index] == "\r" && (next == scalars.endIndex || scalars[next] != "\n"))
            if endsLine {
                lines.append(Substring(scalars[start..<index]))
                start = next
            }
            index = next
        }
        lines.append(Substring(scalars[start...]))
        return lines
    }

    /// The line hashes of each record of `records` whose body has at least
    /// `minimumSimilarLines` of them, by key, its lines read from
    /// `sourceLines`, the file's lines in order. Internal so a meta-test
    /// can feed it lines split another way.
    static func bodyLines(of records: [FunctionRecord], sourceLines: [Substring]) -> [String: [UInt64]] {
        var lines: [String: [UInt64]] = [:]
        for record in records {
            let hashes = bodyLineHashes(record, sourceLines: sourceLines)
            if hashes.count >= minimumSimilarLines {
                lines[record.key] = hashes
            }
        }
        return lines
    }

    /// The record's inner lines (its first and last lines aside), trimmed,
    /// with runs of spaces collapsed and blank and comment-only lines left
    /// out, hashed, sorted and unique.
    private static func bodyLineHashes(_ record: FunctionRecord, sourceLines: [Substring]) -> [UInt64] {
        let first = record.range.start.line
        let last = record.range.end.line
        guard last - first >= minimumBodySpan, last <= sourceLines.count else {
            return []
        }
        return Set(sourceLines[first..<(last - 1)].compactMap(normalised).map(stableHash)).sorted()
    }

    /// The hash of `line`, or nil when it is blank, a comment, or nothing
    /// but punctuation and `commonWords`, which any two places of a function
    /// may share.
    private static func lineHash(_ line: Substring) -> UInt64? {
        guard let text = normalised(line) else {
            return nil
        }
        let words = text.split { ($0.isLetter || $0.isNumber || $0 == "_") == false }
        return words.contains { commonWords.contains(String($0)) == false } ? stableHash(text) : nil
    }

    /// `line` trimmed, with runs of spaces collapsed, or nil when it is
    /// blank or only a comment.
    private static func normalised(_ line: Substring) -> String? {
        let words = line.split(whereSeparator: \.isWhitespace)
        guard let head = words.first, head.hasPrefix("//") == false else {
            return nil
        }
        return words.joined(separator: " ")
    }

    /// FNV-1a over `text`'s UTF-8 bytes; the same in every run.
    static func stableHash(_ text: String) -> UInt64 {
        var hash = hashOffsetBasis
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* hashPrime
        }
        return hash
    }

    /// Each `(blob, path)` in `files` parsed, in parallel, by `blob + "\0" + path`.
    static func parseAll(
        _ files: [WantedFile],
        contents: [String: Data]
    ) -> [String: HistoryFile] {
        let parsed = Parallel.map(files) { file -> HistoryFile? in
            guard let data = contents[file.blob], let source = String(data: data, encoding: .utf8) else {
                return nil
            }
            return parse(source, path: file.path, module: file.module, isTest: file.isTest)
        }
        var result: [String: HistoryFile] = [:]
        for (file, history) in zip(files, parsed) {
            if let history {
                result[file.blob + "\u{0}" + file.path] = history
            }
        }
        return result
    }
}
