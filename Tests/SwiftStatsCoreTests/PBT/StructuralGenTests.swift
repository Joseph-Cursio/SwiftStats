import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the structural identity properties draw (design §3, D14): the
/// comma places of a file, which edits the reparse keeps, and what each
/// edit does to the bytes; and, from a fixed seed, how often P4.2's blank
/// lines and P4.4's commas reach each class. The counts hold under this
/// engine's generator code, this standard library, these fixtures and
/// this collector; a change to any of them, or to a list or range in
/// `BlankLinesGen`, `CommaEditGen` or `TriviaEditGen`, redraws them.
@Suite("Structural edit generators")
struct StructuralGenTests {
    /// The blank lines cases `blankLinesClasses` draws: fewer than design D14's
    /// thousand, which took 3.1 s serially (load average 4.5 to 3.4), since
    /// each draw parses its file twice and collects it once. Run alone, which
    /// pays the fixture corpus's one-time load (about 0.25 s), a hundred and
    /// forty-five take 0.888 s and a hundred and fifty 0.901 s, at the line
    /// (medians of seven runs each, load average 2.7 to 4.9), so this is the
    /// largest multiple of five whose median is within 0.9 s, which leaves a
    /// tenth of a generator meta-test's 1 s for load and noise.
    static let blankLineDraws = 145
    /// The comma cases `commaClasses` draws: fewer than design D14's thousand,
    /// which took 6.4 s serially (load average 4.5 to 3.4), since each draw
    /// parses its file at least three times and collects it once. Run alone,
    /// which pays the fixture corpus's one-time load (about 0.25 s), a hundred
    /// take 0.885 s and a hundred and five 0.905 s (medians of nine and two
    /// runs, load average 2.2 to 4.6), so this is the largest multiple of five
    /// whose median is within 0.9 s, which leaves a tenth of a generator
    /// meta-test's 1 s for load and noise.
    static let commaDraws = 100

    /// A file with each kind of closer, after a list, an opener and a
    /// comma: two array types in the signature, whose comma the reparse
    /// refuses, an array type called as an initialiser and a parenthesised
    /// condition, whose comma it keeps (`[Int,]()` and `if (x,)` parse to
    /// the same node kinds), and an array literal ending in a comma.
    static let closersSource = """
        func run<Value>(_ value: Value, _ list: [Int]) -> [Int] {
            let empty = [Int]()
            if (list.isEmpty) { return [] }
            return [value as? Int ?? 0, 1,] + list.map { $0 }
        }

        """

    @Test("comma places follow every list's last element or comma, and the reparse refuses an array type's")
    func commaPlaces() throws {
        let source = try #require(CorpusSource(path: "Closers.swift", text: Self.closersSource, byteOrderMark: false))
        let sites = CommaEditGen.sites(in: source)
        let kept = sites.indices.filter { CommaCase(source: source, fileIndex: 0, pick: $0) != nil }

        #expect(sites.map(\.closer) == [">", "]", ")", "]", "]", ")", "]"])
        #expect(sites.map(\.change) == [.addition, .addition, .addition, .addition, .addition, .addition, .removal])
        #expect(sites.map(\.isInBody) == [false, false, false, false, true, true, true])
        #expect(kept == [0, 2, 4, 5, 6])
    }

    @Test("a comma added goes right after the list's last token; one removed takes its byte alone")
    func commaEdits() throws {
        let source = try #require(CorpusSource(path: "Closers.swift", text: Self.closersSource, byteOrderMark: true))
        let sites = CommaEditGen.sites(in: source)
        let added = CommaEditGen.edited(source, at: sites[0])
        let removed = CommaEditGen.edited(source, at: sites[6])

        #expect(sites[0].position == SourcePosition(line: 1, column: 18))
        #expect(Array(added[(sites[0].offset - 2)...sites[0].offset]) == Array("ue,".utf8))
        #expect(source.bytes[sites[6].offset] == CommaEditGen.comma)
        #expect(removed.count == source.bytes.count - 1)
        #expect(CommaEditGen.changesOnlyTheComma(added, at: sites[0], in: source))
        #expect(CommaEditGen.changesOnlyTheComma(removed, at: sites[6], in: source))
    }

    /// No case is refused: the fixtures hold no multi-line string
    /// literal, so P4.2's examples carry that class.
    @Test("a hundred and forty-five blank lines cases reach each class of P4.2 an exact number of times")
    func blankLinesClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = BlankLinesGen.cases(in: corpus)
        for _ in 0..<Self.blankLineDraws {
            let trivia = try generator.run(using: &random, limit: 1)
            let source = corpus[trivia.fileIndex]
            let file = try #require(ParsedFileHarness.decoded(source.data, path: source.path))
            let context = FunctionIdentityPBT.context(of: file)
            let records = FunctionCollector.collect(file.tree, context: context)
            let lines = FunctionCollector.topLevelLines(in: file.tree, converter: context.converter)
            let labels = FunctionIdentityPBT.lineLabels(of: trivia, in: source, records: records, statementLines: lines)
            for label in labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a file with top-level statements": 33,
            "a record ending right above the blank lines": 29,
            "a record left in place": 75,
            "a record moved down": 83,
            "a record stretched": 38,
            "a top-level statement moved down": 33,
            "blank lines above a marked line 1": 39,
            "blank lines kept": 145
        ])
    }

    /// No case removes a comma and only one comes before `>`: the fixtures
    /// end few lists in a comma and close few generic clauses, so P4.4's
    /// examples carry those classes.
    @Test("a hundred comma cases reach each class of P4.4 an exact number of times")
    func commaClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = CommaEditGen.cases(in: corpus)
        for _ in 0..<Self.commaDraws {
            let comma = try generator.run(using: &random, limit: IdentityGenTests.attempts)
            let records = IdentityGenTests.records(of: corpus[comma.fileIndex])
            for label in FunctionIdentityPBT.commaLabels(of: comma, records: records) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a comma a record's range holds": 82,
            "a comma in a body": 48,
            "a comma in a declaration": 52,
            "a trailing comma added": 100,
            "before )": 90,
            "before >": 1,
            "before ]": 9
        ])
    }
}
