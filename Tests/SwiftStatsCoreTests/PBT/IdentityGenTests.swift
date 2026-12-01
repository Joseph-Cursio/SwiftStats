import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the identity properties draw (design §3, D14): the literal choice
/// rules keep a body's literals and a file-scope statement's, marking the
/// latter, and refuse those in a signature, a default argument, an
/// attribute, a value-generic argument (in a body too), an `#if`
/// condition, a global's or a stored property's initialiser and a raw
/// string;
/// each kind of literal changes as stated; from a fixed seed, P4.5's cases
/// reach each class an exact number of times, and P4.1's cases (the
/// trivia generator's, from its meta-test's seed) keep an edit of a file
/// with records an exact number of times. The counts hold under this
/// engine's generator code, this standard library, these fixtures and
/// this collector; a change to any of them, or to a list or range in
/// `LiteralEditGen` or `TriviaEditGen`, redraws them.
@Suite("Identity generators")
struct IdentityGenTests {
    /// The cases each meta-test draws. Fewer than D14's thousand: each
    /// draw parses its file two or three times and collects it once (about
    /// 6 ms for a literal, 4 ms for a trivia case, measured at step 18), and a meta-test stays under 1 s. Exact
    /// counts don't need a larger sample.
    static let draws = 100
    /// The attempts allowed per draw: a file without an allowed literal is
    /// drawn again, and few files have none.
    static let attempts = 50
    /// The fixed seed the meta-tests draw from, the trivia meta-test's.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// A file with a literal in each place the choice rules name.
    static let placesSource = """
        #if compiler(>=5.9)
        let flag = true
        #endif
        let global = 10
        print(11)
        struct Rules<let count: Int> {
            var stored = 12
            @available(*, deprecated, message: "old")
            func run(times: Int = 13) -> InlineArray<14, Int> {
                #if swift(>=5.10)
                let local = 15
                #endif
                let text = "a\\(local)b"
                let raw = #"raw"#
                let buffer = InlineArray<3, Int>(repeating: times)
                return InlineArray(repeating: 1.5 + Double(times), count: false ? 16 : 17)
            }
            var computed: Int { 18 }
        }

        """

    /// The records `source` has, walked alone as P4.5 walks it.
    static func records(of source: CorpusSource) -> [FunctionRecord] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        return FunctionCollector.collect(file.tree, context: FunctionIdentityPBT.context(of: file))
    }

    @Test("the choice rules keep a body's and a top-level statement's literals, and refuse signatures and the rest")
    func choiceRules() throws {
        let source = try #require(CorpusSource(path: "Rules.swift", text: Self.placesSource, byteOrderMark: false))
        let sites = LiteralEditGen.sites(in: source)

        #expect(sites.map(\.text) == ["11", "15", "a", "b", "1.5", "false", "16", "17", "18"])
        #expect(sites.map(\.kind) == [
            .integer, .integer, .string, .string, .float, .boolean, .integer, .integer, .integer
        ])
        #expect(sites.map(\.replacement) == ["111", "151", "ax", "bx", "1.51", "true", "161", "171", "181"])
        #expect(sites.map(\.isTopLevel) == [true] + Array(repeating: false, count: 8))
        #expect(sites.map(\.position).prefix(2) == [
            SourcePosition(line: 5, column: 7), SourcePosition(line: 11, column: 21)
        ])
    }

    @Test("a literal's change alters that token's text alone, at its offset")
    func literalChanges() throws {
        let source = try #require(CorpusSource(path: "Rules.swift", text: Self.placesSource, byteOrderMark: true))
        let sites = LiteralEditGen.sites(in: source)
        let edited = sites.map { LiteralEditGen.edited(source, at: $0) }

        #expect(sites.first?.position == SourcePosition(line: 5, column: 7))
        #expect(sites.map { source.bytes[$0.offset] }.prefix(2) == [UInt8(ascii: "1"), UInt8(ascii: "1")])
        #expect(zip(edited, sites).allSatisfy { LiteralEditGen.changesOnlyItsText($0, at: $1, in: source) })
        let lengths = sites.map { source.bytes.count + $0.replacement.utf8.count - $0.text.utf8.count }

        #expect(edited.map(\.count) == lengths)
    }

    /// Two cases land in a file-scope statement: one in top-level code, in
    /// `TopLevel/Sources/TopLevel/main.swift`, which holds 20 of the
    /// corpus's 21 such literals, and one in a `#warning`, which no record
    /// holds.
    @Test("a hundred literal cases reach each class of P4.5 an exact number of times")
    func literalClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = LiteralEditGen.cases(in: corpus)
        for _ in 0..<Self.draws {
            let literal = try generator.run(using: &random, limit: Self.attempts)
            let records = Self.records(of: corpus[literal.fileIndex])
            for label in FunctionIdentityPBT.literalLabels(of: literal, records: records) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a Boolean literal": 5,
            "a literal an accessor's body holds": 4,
            "a literal in a file-scope statement": 2,
            "a literal no record's body holds": 1,
            "a literal on line 1": 2,
            "a literal one record's body holds": 99,
            "a literal several records' bodies hold": 1,
            "a literal top-level code holds": 1,
            "a string literal's segment": 19,
            "an integer literal": 76
        ])
    }

    @Test("a hundred trivia cases keep an edit of a file with records, and one inside a key, an exact number of times")
    func triviaWithRecords() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = TriviaEditGen.cases(in: corpus)
        let required = [FunctionIdentityPBT.keptWithRecords, TriviaEditGen.keptInKey, TriviaEditGen.keptInHeader]
        for _ in 0..<Self.draws {
            let trivia = try generator.run(using: &random, limit: 1)
            let records = Self.records(of: corpus[trivia.fileIndex])
            for label in FunctionIdentityPBT.triviaLabels(of: trivia, records: records) where required.contains(label) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "an edit kept in a file with records": 90,
            "an edit kept inside a key part": 46,
            "an edit kept inside an #if condition or extension header": 18
        ])
    }
}
