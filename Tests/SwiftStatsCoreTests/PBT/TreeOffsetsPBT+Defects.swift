//
//  TreeOffsetsPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects of `TreeOffsets`, fed to its property's check: a CR LF
//  read as two breaks, the byte order mark's 3 bytes counted on every line,
//  and a span cut at the file's end. The first two are answers worked out
//  from a list of line starts and a rule for the mark, and the same answers
//  with neither defect pass.
//

@testable import SwiftStatsCore
import Testing

/// The planted defects' answers and their meta-tests.
extension TreeOffsetsPBT {
    /// The answers over lines that start, in each file, at `starts`, where
    /// `shift` says how many bytes a line's columns count before its start.
    static func planted(starts: [String: [Int]], shift: @escaping (Int, String) -> Int) -> Lookup {
        let offset = { (position: SourcePosition, path: String) -> Int? in
            guard let lines = starts[path], lines.indices.contains(position.line - 1) else {
                return nil
            }
            return lines[position.line - 1] + position.column - 1 - shift(position.line, path)
        }
        return Lookup(
            position: { asked, path in
                guard let lines = starts[path], asked >= 0 else {
                    return nil
                }
                let line = lines.count { $0 <= asked }
                return SourcePosition(line: line, column: asked - lines[line - 1] + 1 + shift(line, path))
            },
            offset: offset,
            line: { asked, path in starts[path]?.count { $0 <= asked } },
            range: { span, path in
                guard let first = offset(span.start, path), let last = offset(span.end, path) else {
                    return nil
                }
                return first..<max(first, last + 1)
            }
        )
    }

    /// Each file of `drawn` and its line starts, a CR LF counted as two
    /// breaks when `splitsPairs` is set.
    static func lineStarts(of drawn: OffsetTextGen.Drawn, splitsPairs: Bool) -> [String: [Int]] {
        Dictionary(uniqueKeysWithValues: drawn.files.map { file in
            let anchor = ByteAnchor(file.bytes)
            let breaks = [ByteAnchor.lineFeed, ByteAnchor.carriageReturn]
            let everyBreak = [0] + anchor.bytes.indices.filter { breaks.contains(anchor.bytes[$0]) }.map { $0 + 1 }
            return (file.path, splitsPairs ? everyBreak : anchor.lineStarts)
        })
    }

    /// The bytes a mark adds to the columns of a line of `drawn`'s files:
    /// to line 1's, or to every line's when `isEverywhere` is set.
    static func shift(of drawn: OffsetTextGen.Drawn, isEverywhere: Bool) -> (Int, String) -> Int {
        let marked = Set(drawn.files.filter(\.isMarked).map(\.path))
        return { line, path in
            (line == 1 || isEverywhere) && marked.contains(path) ? ByteAnchor.byteOrderMark.count : 0
        }
    }

    @Test("a planted defect's answers fail the offsets' law: a CR LF read as two breaks")
    func splitPairDefectDetected() {
        let drawn = Self.example(["a", "\r\n", "b"], isMarked: true)
        let parsed = Self.parsed(drawn)
        let shift = Self.shift(of: drawn, isEverywhere: false)
        let sound = Self.planted(starts: Self.lineStarts(of: drawn, splitsPairs: false), shift: shift)
        let defect = Self.planted(starts: Self.lineStarts(of: drawn, splitsPairs: true), shift: shift)

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: sound), of: drawn, parsed: parsed))
        PlantedDefect.expectDetected("a CR LF read as two breaks", sourceLocation: #_sourceLocation) {
            Self.checkOffsets(Self.reading(of: drawn, by: defect), of: drawn, parsed: parsed)
        }
    }

    @Test("a planted defect's answers fail the offsets' law: the byte order mark counted on every line")
    func markEverywhereDefectDetected() {
        let drawn = Self.example(["a", "\n", "b"], isMarked: true)
        let parsed = Self.parsed(drawn)
        let starts = Self.lineStarts(of: drawn, splitsPairs: false)
        let sound = Self.planted(starts: starts, shift: Self.shift(of: drawn, isEverywhere: false))
        let defect = Self.planted(starts: starts, shift: Self.shift(of: drawn, isEverywhere: true))

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: sound), of: drawn, parsed: parsed))
        PlantedDefect.expectDetected("the mark counted on every line", sourceLocation: #_sourceLocation) {
            Self.checkOffsets(Self.reading(of: drawn, by: defect), of: drawn, parsed: parsed)
        }
    }

    @Test("a planted defect's answers fail the offsets' law: a span cut at the file's end")
    func cutSpanDefectDetected() {
        let drawn = Self.example(["a", "\n", "b"], isMarked: false)
        let parsed = Self.parsed(drawn)
        let sound = Self.lookup(TreeOffsets(parsed))
        let ends = Dictionary(uniqueKeysWithValues: drawn.files.map { ($0.path, $0.text.utf8.count + 1) })
        let cut = { (span: SourceSpan, path: String) in
            sound.range(span, path).map { found in
                found.lowerBound..<max(found.lowerBound, min(found.upperBound, ends[path] ?? 0))
            }
        }
        let defect = Lookup(position: sound.position, offset: sound.offset, line: sound.line, range: cut)

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: sound), of: drawn, parsed: parsed))
        PlantedDefect.expectDetected("a span cut at the file's end", sourceLocation: #_sourceLocation) {
            Self.checkOffsets(Self.reading(of: drawn, by: defect), of: drawn, parsed: parsed)
        }
    }
}
