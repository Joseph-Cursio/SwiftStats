//
//  FunctionIdentityPBT+Appending.swift
//  SwiftStatsCoreTests
//
//  P4.11: appending a uniquely named function to a real file, at its end
//  or at the end of a type's members, adds that function's record alone
//  and changes no other record's key, kind, parent link or body hash; each
//  other record's range moves only as its text does, by the bytes
//  inserted before it. Its check, its classes, the property, its examples
//  (a function appended inside a type, before members of a later type,
//  and at the end of a file with top-level code and a byte order mark),
//  and a meta-test that feeds planted defects' records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.11: a uniquely named function appended.
extension FunctionIdentityPBT {
    /// What P4.11's tally counts when the file has records besides the
    /// new one, the antecedent P4.11 needs: in 867 of `DeclarationGenTests`'s
    /// 1,000 cases (design D14: `(1 - 0.867)^100`, about 2 * 10^-88, is
    /// the chance a run of 100 misses it).
    static let othersKept = "other records kept"
    /// What it counts when some other record's text lies after the
    /// insertion, so its range moves, the antecedent of P4.11's range
    /// clause: in 341 of the 1,000 cases (design D14: `(1 - 0.341)^100`,
    /// about 8 * 10^-19; 25 runs, at about 3 * 10^-5, left it counted and
    /// printed only).
    static let othersMoved = "other records moved"

    /// Two types and top-level code, for appending.
    static let appendSource = """
        struct First {
            func one() -> Int { 1 }
        }
        struct Second { func two() -> Int { 2 } }
        print(First().one())

        """

    /// Where the text at `position` of `source` goes when `append`'s text
    /// is inserted at its offset: its byte offset, moved by the text's
    /// length when it is at or past the offset, read back as a position
    /// of the edited bytes, whose line starts are `lineStarts`.
    static func moved(
        _ position: SourcePosition,
        in source: CorpusSource,
        by append: AppendCase,
        lineStarts: [Int]
    ) -> SourcePosition {
        let lineStart = position.line == 1 ? 0 : source.lineStarts[position.line - 1]
        let offset = lineStart + position.column - 1
        let target = offset >= append.site.offset ? offset + append.text.utf8.count : offset
        let index = max(0, (lineStarts.firstIndex { $0 > target } ?? lineStarts.count) - 1)
        return SourcePosition(line: index + 1, column: target - (index == 0 ? 0 : lineStarts[index]) + 1)
    }

    /// The offset of each line's first byte in `bytes`, a file starting
    /// with a byte order mark of length `markLength`.
    static func lineStarts(of bytes: [UInt8], markLength: Int) -> [Int] {
        [markLength] + bytes.indices.filter { bytes[$0] == CorpusSource.lineFeed }.map { $0 + 1 }
    }

    /// Whether `after`, the records of `append`'s file, `source`, with its
    /// function appended, are `before`, its records, and the new
    /// function's: one record more, the one named as the function, and the
    /// others record for record with the same keys, kinds, parent links
    /// and body hashes, each range moved as `moved` says. Records an issue
    /// for each law that fails.
    static func checkAppend(
        _ append: AppendCase,
        source: CorpusSource,
        before: [FunctionRecord],
        after: [FunctionRecord]
    ) -> Bool {
        let added = after.filter { $0.name == append.name }
        let others = after.filter { $0.name != append.name }
        let starts = lineStarts(of: append.edited, markLength: source.markLength)
        var laws = [
            (after.count == before.count + 1, "gives \(after.count) records, not \(before.count + 1)"),
            (added.count == 1 && added.first?.kind == .function, "gives \(added.count) records named \(append.name)")
        ]
        for (old, new) in zip(before, others) {
            let range = SourceSpan(
                start: moved(old.range.start, in: source, by: append, lineStarts: starts),
                end: moved(old.range.end, in: source, by: append, lineStarts: starts)
            )
            laws.append((identity(old) == identity(new), "changes \(identity(old)) to \(identity(new))"))
            laws.append((new.range == range, "puts \(old.key) at \(text(of: new.range)), not \(text(of: range))"))
        }
        return holds(laws, subject: "collecting \(append.testDescription)")
    }

    /// The classes `append`, whose file has `records`, falls in, for
    /// P4.11's tally: the generator's, and whether other records are kept
    /// and whether one's text lies after the insertion.
    static func appendLabels(of append: AppendCase, records: [FunctionRecord]) -> [String] {
        let after = records.contains { $0.range.end >= append.site.position }
        let classes = [(records.isEmpty == false, othersKept), (after, othersMoved)]
        return (AppendGen.labels(of: append) + classes.filter(\.0).map(\.1)).sorted()
    }

    /// The case appending a function at the place of `appendSource` with
    /// `place`, the `index`th type's members for `.members`, its bytes after a byte order mark
    /// when `byteOrderMark` is set.
    static func appendCase(
        _ place: AppendSite.Place,
        index: Int,
        byteOrderMark: Bool
    ) throws -> (AppendCase, CorpusSource) {
        let path = ParsedFileHarness.defaultPath
        let file = try #require(CorpusSource(path: path, text: Self.appendSource, byteOrderMark: byteOrderMark))
        let append = AppendCase(source: file, fileIndex: 0, inMembers: place == .members, pick: index)
        return (try #require(append), file)
    }

    // MARK: P4.11

    /// Invariant: appending a uniquely named function to a fixture file,
    /// at its end or at the end of a type's or an extension's members,
    /// adds one record, the function's, and changes no other record's
    /// key, kind, parent link or body hash; each other record's range
    /// moves by exactly the bytes inserted before its text.
    /// Why it holds: PRD §6.1 (a key is the declaration and its enclosing
    /// path, never its neighbours; the body hash is the record's own
    /// body; ranges are where the text is).
    /// Why it might not: only places outside every record's body are
    /// drawn (a body holding the function would change its hash and
    /// lines); the name is one the file doesn't hold, so no sibling
    /// number or collision suffix moves.
    /// Oracle: metamorphic, ranges moved by byte offsets read against the
    /// edited bytes' line starts; planted defects: the body hash holding
    /// the record's start line (detected in calibration), the new record
    /// missing, later ranges left in place (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "appending a uniquely named function adds its record and changes no other record's key, hash or text's range",
        .timeLimit(PBTBudget.timeLimit)
    )
    func appendingChangesNoOther() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: AppendGen.cases(in: corpus)) { append in
            PBTTrace.note(append)
            let source = corpus[append.fileIndex]
            guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                  let edited = ParsedFileHarness.decoded(Data(append.edited), path: source.path) else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(append.path)")
                return
            }
            let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
            let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
            Self.appendLabels(of: append, records: before).forEach(tally.fire)
            if Self.checkAppend(append, source: source, before: before, after: after) == false {
                PBTTrace.firstFailure(append, latch: latch)
            }
        }
        tally.report()
        tally.requireFired([Self.othersKept, Self.othersMoved], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a function appended to the first type's members moves the later type's records down two lines")
    func appendedInsideType() throws {
        let (append, source) = try Self.appendCase(.members, index: 0, byteOrderMark: false)
        let (before, after) = try Self.records(of: source, edited: append.edited)

        #expect(Self.checkAppend(append, source: source, before: before, after: after))
        #expect(after.map(\.key) == [
            "Lib::<top-level code> @ \(ParsedFileHarness.defaultPath)", "Lib::First::func one() -> Int",
            "Lib::First::func pbtAppended0()", "Lib::Second::func two() -> Int"
        ])
        #expect(after.map(\.range.start.line) == [7, 2, 4, 6])
    }

    @Test("a function appended at the end of a marked file keeps every other range, line 1's included")
    func appendedAtMarkedEnd() throws {
        let (append, source) = try Self.appendCase(.fileEnd, index: 0, byteOrderMark: true)
        let (before, after) = try Self.records(of: source, edited: append.edited)

        #expect(Self.checkAppend(append, source: source, before: before, after: after))
        #expect(after.filter { $0.name != append.name }.map(\.range) == before.map(\.range))
        #expect(append.site.position == SourcePosition(line: 6, column: 1))
    }

    @Test("a planted defect's records fail P4.11's law")
    func appendDefectsDetected() throws {
        let (append, source) = try Self.appendCase(.members, index: 0, byteOrderMark: false)
        let (before, after) = try Self.records(of: source, edited: append.edited)
        let missing = after.filter { $0.name != append.name }
        let unmoved = after.map { record in
            let old = before.first { $0.key == record.key }
            return Self.copy(of: record, bodyHash: record.bodyHash, range: old?.range ?? record.range)
        }

        #expect(Self.checkAppend(append, source: source, before: before, after: after))
        PlantedDefect.expectDetected("the new function's record missing", sourceLocation: #_sourceLocation) {
            Self.checkAppend(append, source: source, before: before, after: missing)
        }
        PlantedDefect.expectDetected("later ranges left in place", sourceLocation: #_sourceLocation) {
            Self.checkAppend(append, source: source, before: before, after: unmoved)
        }
    }
}
