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
    /// The literal cases `literalClasses` draws: fewer than design D14's
    /// thousand, which took 6.6 s serially (load average 4.5 to 3.4), since
    /// each draw parses its file two or three times and collects it once. Run
    /// alone, which pays the fixture corpus's one-time load (about 0.25 s), a
    /// hundred take 0.896 s and a hundred and five 0.927 s (medians of eleven
    /// and two runs, load average 2.5 to 5.4), so this is the largest multiple
    /// of five whose median is within 0.9 s, which leaves a tenth of a
    /// generator meta-test's 1 s for load and noise.
    static let literalDraws = 100
    /// The trivia cases `triviaWithRecords` draws: fewer than design D14's
    /// thousand, which took 7.0 s serially (load average 4.5 to 3.4), since
    /// each draw parses its file at least twice and collects it once. Run
    /// alone, which pays the fixture corpus's one-time load (about 0.25 s),
    /// eighty take 0.870 s and eighty-five 0.906 s (medians of seven and two
    /// runs, load average 2.8 to 5.2), so this is the largest multiple of five
    /// whose median is within 0.9 s, which leaves a tenth of a generator
    /// meta-test's 1 s for load and noise. The hundred drawn before the
    /// hardening PR took 0.996 s alone (two runs, load average 2.5 to 2.6).
    static let triviaDraws = 80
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
    /// an allowed literal is drawn again (`LiteralEditGen`'s header), so 65
    /// cases land in a file-scope statement, not half: 64 in top-level
    /// code, most in `TopLevel/Sources/TopLevel/main.swift`, which holds 20
    /// of the corpus's 21 such literals, and one in a `#warning`, which no
    /// record holds. Each kind of statement P4.5 requires comes in at least
    /// 30 (`FunctionIdentityPBT.literalRuns`).
    @Test("a hundred literal cases reach each class of P4.5 an exact number of times")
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
            "a Boolean literal": 13,
            "a float literal": 2,
            "a literal an accessor's body holds": 4,
            "a literal in a file-scope expression": 30,
            "a literal in a file-scope loop, if, guard or other statement": 34,
            "a literal in a file-scope statement": 65,
            "a literal in a statement of a file-scope #if clause": 41,
            "a literal no record's body holds": 1,
            "a literal one record's body holds": 99,
            "a literal several records' bodies hold": 1,
            "a literal top-level code holds": 64,
            "a string literal's segment": 26,
            "an integer literal": 59
        ])
    }

    @Test("eighty trivia cases keep edits with records, in a key and beside a range's end an exact number of times")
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
            "an edit kept beside a range's end": 27,
            "an edit kept in a file with records": 72,
            "an edit kept inside a key part": 37,
            "an edit kept inside an #if condition or extension header": 16
        ])
    }
}
