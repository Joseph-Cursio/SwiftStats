//
//  FunctionIdentityPBT+Trivia.swift
//  SwiftStatsCoreTests
//
//  P4.1's examples, each calling its shared check: every kind of trivia
//  edit at once in signatures and bodies of a file with nested functions,
//  accessors and a subscript; the fixture file that starts with a byte
//  order mark losing it while gaining CR LF line ends and comments; how
//  many walks the soak makes; and a meta-test that feeds planted
//  defects' records to the check.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// P4.1's examples.
extension FunctionIdentityPBT {
    /// Declarations of every record kind but top-level code.
    static let everyKind = """
        struct Counter {
            private var stored = 0
            var doubled: Int { stored * 2 }
            var value: Int {
                get { stored }
                set(newCount) { stored = newCount }
            }

            init(start: Int) {
                stored = start
            }

            subscript(offset: Int) -> Int { stored + offset }

            func bump(by step: Int = 1) -> Int {
                func clamp(_ raw: Int) -> Int { max(raw, 0) }
                return clamp(stored + step)
            }
        }

        """

    /// An edit of `kind` placed by `token`, inserting `amount`, covering
    /// `span` lines, with comment `variant`.
    static func edit(_ kind: TriviaEdit.Kind, _ token: Int, amount: Int, span: Int, variant: Int) -> TriviaEdit {
        TriviaEdit(kind: kind, token: token, amount: amount, span: span, variant: variant)
    }

    /// `records` with each key followed by the record's start line, as a
    /// planted defect gives them.
    static func keyingLines(_ records: [FunctionRecord]) -> [FunctionRecord] {
        records.map { record in
            record.replacingKeys(key: record.key + ":\(record.range.start.line)", parentKey: record.parentKey)
        }
    }

    /// `records` with each body hash followed by the number of lines the
    /// record spans, as a planted defect gives them.
    static func hashingLineCounts(_ records: [FunctionRecord]) -> [FunctionRecord] {
        replacingHashes(of: records, with: records.map { "\($0.bodyHash)+\($0.range.end.line - $0.range.start.line)" })
    }

    @Test("every kind of trivia edit at once, in signatures and bodies, changes no record's identity")
    func everyEditKeepsIdentity() throws {
        let source = try Self.corpusSource(Self.everyKind)
        let edits = TriviaEditGen.kinds.enumerated().map { index, kind in
            Self.edit(kind, index * 7 + 3, amount: index % 4 + 1, span: index + 1, variant: index)
        }
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(trivia.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkTrivia(before: before, after: after))
        #expect(trivia.refused.isEmpty)
        #expect(before.count == 7)
        #expect(edited.hasByteOrderMark)
    }

    @Test("a fixture file starting with a byte order mark loses it, gains CR LF and comments, and keeps every identity")
    func markedFixtureKeepsIdentity() throws {
        let source = try #require(SourceCorpus.fixtures.first { $0.path == "Index/Sources/IndexCore/Bom.swift" })
        let edits = [
            Self.edit(.byteOrderMark, 0, amount: 1, span: 1, variant: 0),
            Self.edit(.crlfFile, 0, amount: 1, span: 1, variant: 0),
            Self.edit(.lineComment, 0, amount: 1, span: 1, variant: 1),
            Self.edit(.blockComment, 5, amount: 1, span: 1, variant: 0)
        ]
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)
        let original = try #require(ParsedFileHarness.decoded(source.data, path: source.path))
        let edited = try #require(ParsedFileHarness.decoded(Data(trivia.edited), path: source.path))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkTrivia(before: before, after: after))
        #expect(trivia.refused.isEmpty)
        #expect(original.hasByteOrderMark && edited.hasByteOrderMark == false)
        #expect(before.isEmpty == false)
    }

    @Test("the soak walks every file, as often as P4.1's runs at its scale cover, at least once")
    func soakWalksCoverRuns() {
        #expect(Self.soakWalks(runs: 50, files: 720) == 1)
        #expect(Self.soakWalks(runs: 720, files: 720) == 1)
        #expect(Self.soakWalks(runs: 2_500, files: 720) == 4)
        #expect(Self.soakWalks(runs: Int.max, files: 720) == Int.max / 720 + 1)
        #expect(Self.soakWalks(runs: 50, files: 0) == 1)
    }

    @Test("a planted defect's records fail P4.1's law")
    func triviaDefectsDetected() throws {
        let source = try Self.corpusSource(Self.everyKind)
        let blankLines = [Self.edit(.blankLines, 0, amount: 2, span: 1, variant: 0)]
        let lineBreak = [Self.edit(.lineBreak, 30, amount: 1, span: 1, variant: 0)]
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let moved = try #require(ParsedFileHarness.decoded(Data(TriviaEditor.edited(source, by: blankLines))))
        let broken = try #require(ParsedFileHarness.decoded(Data(TriviaEditor.edited(source, by: lineBreak))))
        let afterMoving = FunctionCollector.collect(moved.tree, context: Self.context(of: moved))
        let afterBreaking = FunctionCollector.collect(broken.tree, context: Self.context(of: broken))

        #expect(TriviaEditGen.keptIndices(of: lineBreak, in: source) == [0])
        #expect(Self.checkTrivia(before: before, after: afterMoving))
        #expect(Self.checkTrivia(before: before, after: afterBreaking))
        PlantedDefect.expectDetected("keys holding the start line", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(before: Self.keyingLines(before), after: Self.keyingLines(afterMoving))
        }
        PlantedDefect.expectDetected("the body hash counting lines", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(before: Self.hashingLineCounts(before), after: Self.hashingLineCounts(afterBreaking))
        }
    }
}
