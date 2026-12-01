import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the identity properties draw (design §3, D14): the literal choice
/// rules keep a body's literals and a file-scope statement's, marking the
/// latter by their statement's kind and whether an `#if` clause holds
/// it, and refuse those in a signature, a default argument, an
/// attribute, a value-generic argument (in a body too), an `#if`
/// condition, a global's or a stored property's initialiser and a raw
/// string; the corpus's top-level code literals are found reading only
/// the files whose top level holds a statement;
/// each kind of literal changes as stated; from a fixed seed, P4.5's cases
/// reach each class an exact number of times, and P4.1's cases (the
/// trivia generator's, from its meta-test's seed) keep an edit of a file
/// with records, one inside a key part or header and one beside a
/// range's end an exact number of times. The counts hold under this
/// engine's generator code, this standard library, these fixtures and
/// this collector; a change to any of them, or to a list or range in
/// `LiteralEditGen` or `TriviaEditGen`, redraws them.
@Suite("Identity generators")
struct IdentityGenTests {
    /// The literal cases `literalClasses` draws: design D14's thousand. Each
    /// draw parses its file two or three times and collects it once, so the
    /// thousand take 6.9 s run alone, serially, the fixture corpus's one-time
    /// load (about 0.25 s) included (median of three runs, 6.9 to 7.2 s, load
    /// average 5.3 to 7.8), within the 16 s that leaves a fifth of a
    /// generator meta-test's 20 s limit for load and noise.
    static let literalDraws = 1_000
    /// The trivia cases `triviaWithRecords` draws: design D14's thousand.
    /// Each draw parses its file at least twice and collects it once, so the
    /// thousand take 7.3 s run alone, serially, the fixture corpus's load
    /// included (median of three runs, 7.3 to 7.4 s, load average 5.3 to
    /// 7.8), within the 16 s that leaves a fifth of a generator meta-test's
    /// 20 s limit for load and noise.
    static let triviaDraws = 1_000
    /// The attempts allowed per draw: a file without an allowed literal is
    /// drawn again, and 39 of the 123 fixture files have none.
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

    @Test("a file-scope literal is marked by its statement's kind and whether an #if clause holds it")
    func fileScopeKinds() throws {
        let text = """
            print(1)
            for index in 0..<2 { print(index) }
            #if DEBUG
            print(3)
            if true { print(4) }
            #warning("later")
            #endif
            func run() { print(5) }

            """
        let source = try #require(CorpusSource(path: "main.swift", text: text, byteOrderMark: false))
        let sites = LiteralEditGen.sites(in: source)
        let declared = try #require(CorpusSource(
            path: "Run.swift", text: "#if DEBUG\nfunc run() { print(1) }\n#endif\n", byteOrderMark: false
        ))

        #expect(sites.map(\.text) == ["1", "0", "2", "3", "true", "4", "later", "5"])
        #expect(sites.map(\.isTopLevel) == [true, true, true, true, true, true, true, false])
        #expect(sites.map(\.isInFileScopeExpression) == [true, false, false, true, false, false, false, false])
        #expect(sites.map(\.isInFileScopeClause) == [false, false, false, true, true, true, true, false])
        #expect(source.hasFileScopeStatement && declared.hasFileScopeStatement == false)
        #expect(LiteralEditGen.topLevelSites(in: [declared, source]).map(\.file) == Array(repeating: 1, count: 6))
        #expect(LiteralEditGen.topLevelSites(in: [declared, source]).map(\.site) == Array(sites.prefix(6)))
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

    /// Half the draws aim at top-level code, and a draw of a file without
    /// an allowed literal is drawn again (`LiteralEditGen`'s header), so 604
    /// cases land in a file-scope statement, not half: 601 in top-level
    /// code, most in `TopLevel/Sources/TopLevel/main.swift`, which holds 20
    /// of the corpus's 21 such literals, and three in a `#warning`, which no
    /// record holds. Each kind of statement P4.5 requires comes in at least
    /// 256 (`FunctionIdentityPBT.literalRuns`). One case changes a literal
    /// on a file's first line.
    @Test("a thousand literal cases reach each class of P4.5 an exact number of times")
    func literalClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = LiteralEditGen.cases(in: corpus)
        for _ in 0..<Self.literalDraws {
            let literal = try generator.run(using: &random, limit: Self.attempts)
            let records = Self.records(of: corpus[literal.fileIndex])
            for label in FunctionIdentityPBT.literalLabels(of: literal, records: records) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a Boolean literal": 68,
            "a float literal": 20,
            "a literal an accessor's body holds": 28,
            "a literal in a file-scope expression": 256,
            "a literal in a file-scope loop, if, guard or other statement": 345,
            "a literal in a file-scope statement": 604,
            "a literal in a statement of a file-scope #if clause": 402,
            "a literal no record's body holds": 3,
            "a literal on line 1": 1,
            "a literal one record's body holds": 997,
            "a literal several records' bodies hold": 15,
            "a literal top-level code holds": 601,
            "a string literal's segment": 297,
            "an integer literal": 615
        ])
    }

    @Test("a thousand trivia cases keep edits with records, in a key and beside a range's end an exact number of times")
    func triviaWithRecords() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = TriviaEditGen.cases(in: corpus)
        let required = [
            FunctionIdentityPBT.keptWithRecords, FunctionIdentityPBT.keptBesideEnd, TriviaEditGen.keptInKey,
            TriviaEditGen.keptInHeader
        ]
        for _ in 0..<Self.triviaDraws {
            let trivia = try generator.run(using: &random, limit: 1)
            let records = Self.records(of: corpus[trivia.fileIndex])
            let labels = FunctionIdentityPBT.triviaLabels(of: trivia, in: corpus[trivia.fileIndex], records: records)
            for label in labels where required.contains(label) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "an edit kept beside a range's end": 350,
            "an edit kept in a file with records": 902,
            "an edit kept inside a key part": 466,
            "an edit kept inside an #if condition or extension header": 207
        ])
    }
}
