//
//  FunctionIdentityPBT+Trivia.swift
//  SwiftStatsCoreTests
//
//  P4.1's examples, each calling its shared check: every kind of trivia
//  edit at once in signatures and bodies of a file with nested functions,
//  accessors and a subscript; spaces, tabs or block comments before every
//  token strictly inside a key part of a file whose keys hold `#if`
//  conditions, extension headers, generic clauses and multi-token types;
//  the fixture file that starts with a byte order mark losing it while
//  gaining CR LF line ends and comments; how many walks the soak makes,
//  and its time limit; and a meta-test that feeds planted defects'
//  records to the check: keys holding the start line, the body hash
//  counting lines, and ranges ending a byte late, which CR LF line ends
//  show.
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

    /// Declarations whose keys are rendered from many tokens: functions in
    /// an `#if` and an `#elseif` clause with multi-token conditions, and
    /// members of an extension of a dotted type with a where clause, with
    /// generic clauses, effects and multi-token parameter and return types.
    static let keyPartsSource = """
        #if os(macOS) && arch(arm64)
        func mac(_ values: [String: Int]) -> Set<String> { Set(values.keys) }
        #elseif canImport(Glibc) || os(Linux)
        func linux() async throws -> Int { 1 }
        #endif
        extension Swift.Array where Element == Int {
            func total<Value: Numeric>(of values: [Value]) -> (sum: Value, size: Int) where Value: Comparable {
                (values.reduce(0, +), values.count)
            }
            var doubled: [Int] { map { $0 * 2 } }
            subscript(safe index: Int) -> [Int] { [self[index]] }
            init<Source: Sequence>(copying source: Source) where Source.Element == Int { self.init(source) }
        }

        """

    /// An edit of `kind` placed by `token`, inserting `amount`, covering
    /// `span` lines, with comment `variant`.
    static func edit(_ kind: TriviaEdit.Kind, _ token: Int, amount: Int, span: Int, variant: Int) -> TriviaEdit {
        TriviaEdit(kind: kind, token: token, amount: amount, span: span, variant: variant, aim: .anywhere)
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

    /// `records` with each range ending a byte later, on the byte after
    /// its last, as a planted defect gives them (`end.utf8Offset` for
    /// `end.utf8Offset - 1` in `FileContext.span(from:to:)`): a defect
    /// like `FileContext+Spans` 68:95's mutant, `+ 1` for `- 1`, but one
    /// byte nearer, since that mutant ends two bytes past the last.
    static func endingLate(_ records: [FunctionRecord]) -> [FunctionRecord] {
        records.map { record in
            let end = SourcePosition(line: record.range.end.line, column: record.range.end.column + 1)
            return copy(of: record, bodyHash: record.bodyHash, range: SourceSpan(start: record.range.start, end: end))
        }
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

        #expect(Self.checkTrivia(before: before, after: after, files: (source.bytes, trivia.edited)))
        #expect(trivia.refused.isEmpty)
        #expect(before.count == 7)
        #expect(edited.hasByteOrderMark)
    }

    @Test(
        "trivia before every token inside every key part, #if conditions and extension headers too, changes no key",
        arguments: [TriviaEdit.Kind.spaces, .tabs, .blockComment]
    )
    func keyPartsKeepIdentity(kind: TriviaEdit.Kind) throws {
        let source = try Self.corpusSource(Self.keyPartsSource)
        let edits = source.keyTokens.indices.map { index in
            TriviaEdit(kind: kind, token: index, amount: 2, span: 1, variant: index, aim: .keyPart)
        }
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(trivia.edited)))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))

        #expect(Self.checkTrivia(before: before, after: after, files: (source.bytes, trivia.edited)))
        #expect(trivia.refused.isEmpty, "refused: \(trivia.refusedText)")
        #expect(trivia.keptInKey && trivia.keptInHeader)
        #expect(source.keyTokens.count == 63 && source.headerTokens.count == 21)
        #expect(before.map(\.key) == [
            "Lib::func mac(_: [String: Int]) -> Set<String> #if os(macOS) && arch(arm64)",
            "Lib::func linux() async throws -> Int #if !(os(macOS) && arch(arm64)) && (canImport(Glibc) || os(Linux))",
            "Lib::Swift.Array where Element == Int::func total<Value: Numeric>(of: [Value]) -> (sum: Value, size: Int) "
                + "where Value: Comparable",
            "Lib::Swift.Array where Element == Int::var doubled: [Int] { get }",
            "Lib::Swift.Array where Element == Int::subscript(safe: Int) -> [Int]",
            "Lib::Swift.Array where Element == Int::init<Source: Sequence>(copying: Source) where Source.Element == Int"
        ])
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

        #expect(Self.checkTrivia(before: before, after: after, files: (source.bytes, trivia.edited)))
        #expect(trivia.refused.isEmpty)
        #expect(original.hasByteOrderMark && edited.hasByteOrderMark == false)
        #expect(before.isEmpty == false)
    }

    @Test("the soak walks every file, as often as its runs at its scale cover, at least once")
    func soakWalksCoverRuns() {
        #expect(Self.soakWalks(runs: PBTBudget.runs(Self.soakRuns, scale: 10), files: 720) == 1)
        #expect(Self.soakWalks(runs: 50, files: 720) == 1)
        #expect(Self.soakWalks(runs: 720, files: 720) == 1)
        #expect(Self.soakWalks(runs: 2_500, files: 720) == 4)
        #expect(Self.soakWalks(runs: Int.max, files: 720) == Int.max / 720 + 1)
        #expect(Self.soakWalks(runs: 50, files: 0) == 1)
    }

    @Test("the soak's time limit fits one whole walk at any scale, and grows a minute per unit of scale past it")
    func soakTimeLimitFitsAWalk() {
        #expect(Self.soakMinutes(scale: 2) == Self.soakMinimumMinutes)
        #expect(Self.soakMinutes(scale: Self.soakMinimumMinutes) == Self.soakMinimumMinutes)
        #expect(Self.soakMinutes(scale: 100) == 100)
        #expect(Self.soakMinutes(scale: PBTBudget.maximumScale) == PBTBudget.maximumScale)
    }

    @Test("a planted defect's records fail P4.1's law")
    func triviaDefectsDetected() throws {
        let source = try Self.corpusSource(Self.everyKind)
        let blankLines = [Self.edit(.blankLines, 0, amount: 2, span: 1, variant: 0)]
        let lineBreak = [Self.edit(.lineBreak, 30, amount: 1, span: 1, variant: 0)]
        let crlf = [Self.edit(.crlfFile, 0, amount: 1, span: 1, variant: 0)]
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
        let edits = [blankLines, lineBreak, crlf].map { TriviaEditor.edited(source, by: $0) }
        let afters = try edits.map { bytes in
            let file = try #require(ParsedFileHarness.decoded(Data(bytes)))
            return FunctionCollector.collect(file.tree, context: Self.context(of: file))
        }

        #expect(TriviaEditGen.keptIndices(of: lineBreak, in: source) == [0])
        for (after, bytes) in zip(afters, edits) {
            #expect(Self.checkTrivia(before: before, after: after, files: (source.bytes, bytes)))
        }
        PlantedDefect.expectDetected("keys holding the start line", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(
                before: Self.keyingLines(before), after: Self.keyingLines(afters[0]), files: (source.bytes, edits[0])
            )
        }
        PlantedDefect.expectDetected("the body hash counting lines", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(
                before: Self.hashingLineCounts(before),
                after: Self.hashingLineCounts(afters[1]),
                files: (source.bytes, edits[1])
            )
        }
        PlantedDefect.expectDetected("ranges ending a byte late", sourceLocation: #_sourceLocation) {
            Self.checkTrivia(
                before: Self.endingLate(before), after: Self.endingLate(afters[2]), files: (source.bytes, edits[2])
            )
        }
    }
}
