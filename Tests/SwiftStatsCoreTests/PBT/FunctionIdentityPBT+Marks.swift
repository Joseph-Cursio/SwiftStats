//
//  FunctionIdentityPBT+Marks.swift
//  SwiftStatsCoreTests
//
//  P4.3, a walk over every fixture file: a byte order mark added to its
//  bytes keeps every key and body hash and moves line 1's columns by
//  exactly 3, through the scan's own decode. Its check, the walk, a
//  meta-test feeding planted defects' records to the check, and the pin
//  of what CR LF line ends do today to the body hash of a multi-line
//  string literal (decision U9: kept).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// P4.3, and CR LF across a multi-line string literal.
extension FunctionIdentityPBT {
    /// The columns a byte order mark adds to line 1: its UTF-8 bytes.
    static let markColumns = ParsedFileHarness.byteOrderMarkBytes.count

    /// A function returning a multi-line string literal of two lines, so
    /// a line break lies inside its text.
    static let banner = """
        func banner() -> String {
            \"""
            first
            second
            \"""
        }

        """

    /// `position` moved as a byte order mark moves it: by `markColumns`
    /// columns on line 1, not at all elsewhere.
    static func marked(_ position: SourcePosition) -> SourcePosition {
        SourcePosition(line: position.line, column: position.column + (position.line == 1 ? markColumns : 0))
    }

    /// `position` moved by `markColumns` columns, whatever its line, as a
    /// planted defect moves it.
    static func shifted(_ position: SourcePosition) -> SourcePosition {
        SourcePosition(line: position.line, column: position.column + markColumns)
    }

    /// Whether `marked`, the records of a file whose bytes start with a
    /// byte order mark, are `plain`, its records without the mark, record
    /// for record: the same keys, kinds, parent links and body hashes, and
    /// ranges whose line-1 ends move by `markColumns` columns and whose
    /// other ends don't move. Records an issue for each law that fails.
    static func checkMark(plain: [FunctionRecord], marked: [FunctionRecord]) -> Bool {
        var laws = [(plain.count == marked.count, "gives \(marked.count) records, not \(plain.count)")]
        for (old, new) in zip(plain, marked) {
            laws.append((identity(old) == identity(new), "changes \(identity(old)) to \(identity(new))"))
            let expected = SourceSpan(start: Self.marked(old.range.start), end: Self.marked(old.range.end))
            laws.append((new.range == expected, "places \(old.key) at \(new.range), not \(expected)"))
        }
        return holds(laws, subject: "collecting the file with a byte order mark")
    }

    // MARK: P4.3

    /// Invariant: a byte order mark added to a fixture file's bytes (to
    /// the bytes without it, for a file that starts with one) keeps every
    /// record's key, kind, parent link and body hash, and moves each
    /// range's line-1 ends by exactly 3 columns and no other end.
    /// Why it holds: `SourceDecoding` (decoding drops one byte order mark,
    /// as Sitrep's reading does; the compiler still counts its 3 bytes on
    /// line 1, so line-1 columns move by its length); M0's BOM bug, where
    /// the mark reached the hash.
    /// Why it might not: a second mark after the first is text, not a mark,
    /// so a file is walked without its own mark first; only files with a
    /// record on line 1 (the two `Bom.swift` files) test the move, the
    /// others its absence.
    /// Oracle: metamorphic, a walk over the corpus (design D14), through
    /// the scan's decode; planted defects: the offset dropped and the
    /// offset applied to every line (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "a byte order mark added to a fixture file keeps every key and body hash and moves only line 1's ends, by 3",
        .timeLimit(PBTBudget.timeLimit),
        arguments: SourceCorpus.fixtures
    )
    func markMovesFirstLine(source: CorpusSource) throws {
        let text = Array(source.bytes.dropFirst(source.markLength))
        let plain = try #require(ParsedFileHarness.decoded(Data(text), path: source.path))
        let marked = try #require(ParsedFileHarness.decoded(
            Data(ParsedFileHarness.byteOrderMarkBytes + text),
            path: source.path
        ))
        let before = FunctionCollector.collect(plain.tree, context: Self.context(of: plain))
        let after = FunctionCollector.collect(marked.tree, context: Self.context(of: marked))

        #expect(Self.checkMark(plain: before, marked: after))
    }

    @Test("a planted defect's records fail P4.3's law")
    func markDefectsDetected() throws {
        let source = try #require(SourceCorpus.fixtures.first { $0.path == "Coverage/Sources/Probe/Bom.swift" })
        let text = Array(source.bytes.dropFirst(source.markLength))
        let plain = try #require(ParsedFileHarness.decoded(Data(text), path: source.path))
        let marked = try #require(ParsedFileHarness.decoded(Data(source.bytes), path: source.path))
        let before = FunctionCollector.collect(plain.tree, context: Self.context(of: plain))
        let after = FunctionCollector.collect(marked.tree, context: Self.context(of: marked))
        let shiftedEverywhere = before.map { record in
            Self.copy(of: record, bodyHash: record.bodyHash, range: SourceSpan(
                start: Self.shifted(record.range.start),
                end: Self.shifted(record.range.end)
            ))
        }

        #expect(before.first?.range.start == SourcePosition(line: 1, column: 1))
        #expect(Self.checkMark(plain: before, marked: after))
        PlantedDefect.expectDetected("the byte order mark's offset dropped", sourceLocation: #_sourceLocation) {
            Self.checkMark(plain: before, marked: before)
        }
        PlantedDefect.expectDetected("the offset applied to every line", sourceLocation: #_sourceLocation) {
            Self.checkMark(plain: before, marked: shiftedEverywhere)
        }
    }

    @Test("U9: CR LF line ends inside a multi-line string literal change its body hash today, and no key")
    func crlfLiteralChangesHash() throws {
        let crlf = Self.banner.replacingOccurrences(of: "\n", with: "\r\n")
        let plain = try #require(ParsedFileHarness.decoded(Data(Self.banner.utf8)))
        let converted = try #require(ParsedFileHarness.decoded(Data(crlf.utf8)))
        let before = FunctionCollector.collect(plain.tree, context: Self.context(of: plain))
        let after = FunctionCollector.collect(converted.tree, context: Self.context(of: converted))
        let source = try Self.corpusSource(Self.banner)
        let wholeFile = Self.edit(.crlfFile, 0, amount: 1, span: 1, variant: 0)

        #expect(before.map(\.key) == ["Lib::func banner() -> String"])
        #expect(after.map(\.key) == before.map(\.key))
        #expect(after.map(\.bodyHash) != before.map(\.bodyHash))
        #expect(TriviaEditGen.keptIndices(of: [wholeFile], in: source).isEmpty)
    }
}
