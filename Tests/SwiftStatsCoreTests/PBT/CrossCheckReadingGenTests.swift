import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the facts drawn with a report's decisions reach (M7b design §5.4,
/// §9.4, census): from a fixed seed, a thousand draws hold each options of
/// the index run, each form of the `parentKey` chains, each schema, and
/// syntax edges with and without a count of their references inside an
/// `#if`, and each way a function record's USR tells a local type apart or
/// doesn't, an exact number of times; what 200 runs must reach comes often
/// enough; and each decision does what it says to the facts, and nothing
/// else. The counts hold under this engine's generator code; a change to it,
/// or to a pool or weight in `CrossCheckFactsGen`, redraws them.
@Suite("Cross-check reading generator")
struct CrossCheckReadingGenTests {
    /// The runs a property that reads a written report makes.
    static let readingRuns = 200
    /// The census: how many of the thousand draws reach each label.
    static let census: [String: Int] = [
        "a `parentKey` chain cut short": 249,
        "a `parentKey` loop": 261,
        "a local type told apart by an accessor's USR": 553,
        "a local type told apart by its function": 992,
        "a local type told apart in a function nested in one with a USR": 574,
        "a local type whose function has no USR or an Objective-C one": 805,
        "a schema from before M7": 300,
        "a syntax edge whose references inside an `#if` weren't counted": 884,
        "a syntax edge with references inside an `#if`": 954,
        "a type edge naming a local type told apart": 601,
        "chains cut": 249,
        "chains mutualLoop": 119,
        "chains ownLoop": 142,
        "chains whole": 490,
        "index options amongOthers": 233,
        "index options empty": 113,
        "index options mention": 86,
        "index options older": 206,
        "index options others": 88,
        "index options rule": 274,
        "index rows with no `edges:` option": 287,
        "schema 1": 88,
        "schema 8": 212,
        "schema 9": 94,
        "schema \(ScanReport.currentSchemaVersion)": 606,
        "two local types of one name in one function": 304,
        "two local types of one name told apart": 353
    ]

    /// Every draw of the thousand, from the fixed seed.
    private static func forEachDraw(_ body: (CrossCheckFactsGen.ReadingDraw) throws -> Void) throws {
        var random = CrossCheckFactsGenTests.seeded
        for _ in 0..<CrossCheckFactsGenTests.draws {
            try body(CrossCheckFactsGen.withReading.run(using: &random, limit: CrossCheckFactsGenTests.attempts))
        }
    }

    /// Every list and value of `facts`.
    private static func parts(_ facts: CrossCheckFacts) -> [AnyHashable] {
        [
            facts.schemaVersion, facts.indexRun, facts.targets, facts.syntaxTypes, facts.syntaxEdges,
            facts.syntaxCycles, facts.syntaxPairs, facts.moduleValues, facts.indexTypes, facts.typeEdges,
            facts.systemModules, facts.moduleEdges, facts.typeRecords, facts.functionTypes
        ]
    }

    /// The nested records of `functions` whose `parentKey`s come back to a
    /// record already met.
    private static func looping(_ functions: [String: CrossCheckFacts.FunctionType]) -> Set<String> {
        Set(functions.keys.filter { start in
            var met: Set = [start]
            var next = functions[start]?.parentKey
            while let key = next, met.insert(key).inserted {
                next = functions[key]?.parentKey
            }
            return next != nil
        })
    }

    /// `facts` with each row's USR as `drawn` gives it, less its function's,
    /// and no function in the keys of the `typeEdge` rows.
    private static func withoutFunctions(_ facts: CrossCheckFacts) -> CrossCheckFacts {
        var plain = facts
        plain.indexTypes = facts.indexTypes.map { row in
            IndexTypeRow(
                module: row.module,
                typePath: row.typePath,
                typeFile: row.typeFile,
                usr: "s:" + (row.usr.components(separatedBy: "s:").last ?? ""),
                referrersSameModule: row.referrersSameModule,
                referrersOtherModules: row.referrersOtherModules,
                referrersTests: row.referrersTests,
                cycle: row.cycle
            )
        }
        plain.typeEdges = facts.typeEdges.map { row in
            CrossCheckFacts.TypeEdge(
                target: withoutFunction(row.target),
                source: row.source.map(withoutFunction),
                container: row.container,
                mask: row.mask,
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
        return plain
    }

    /// `key` with no function.
    private static func withoutFunction(_ key: CrossCheckKey) -> CrossCheckKey {
        var key = key
        key.localTo = ""
        return key
    }

    @Test("a thousand draws reach each option, form of chains, schema, kind of edge and local type exactly so often")
    func classes() throws {
        var counts: [String: Int] = [:]
        try Self.forEachDraw { draw in
            for label in CrossCheckFactsGen.labels(of: draw) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("""
        rows without a rule, a cut chain, a loop, an early schema, either kind of edge and each kind of local type \
        come often enough
        """)
    func labelsComeOften() {
        let floor = CrossCheckFactsGenTests.floor(runs: Self.readingRuns)
        for label in CrossCheckFactsGen.readingLabels {
            #expect(Double(Self.census[label] ?? 0) >= floor, Comment(rawValue: label))
        }
    }

    @Test("a cut chain names a record that isn't there, a loop never ends, and a whole chain does neither")
    func chainsAreAsDecided() throws {
        try Self.forEachDraw { draw in
            let functions = draw.facts.functionTypes
            let missing = functions.values.compactMap(\.parentKey).filter { functions[$0] == nil }
            let loops = Self.looping(functions)

            #expect(Set(CrossCheckFactsGen.nestedRecords).isSubset(of: functions.keys))
            #expect(draw.nested.isEmpty == (draw.form == .whole))
            #expect(missing.count == (draw.form == .cut ? draw.nested.count : 0))
            #expect(loops.isSuperset(of: draw.form == .ownLoop || draw.form == .mutualLoop ? draw.nested : []))
            #expect(loops.isEmpty == (draw.form == .whole || draw.form == .cut))
            #expect(draw.form != .whole || functions == draw.drawn.facts.functionTypes)
        }
    }

    @Test("""
        only the schema, the run, the chains, the local types' functions and, in what is expected without a rule, the \
        index's two lists change
        """)
    func otherFactsStay() throws {
        try Self.forEachDraw { draw in
            var back = Self.withoutFunctions(draw.facts)
            back.schemaVersion = draw.drawn.facts.schemaVersion
            back.indexRun = draw.drawn.facts.indexRun
            back.functionTypes = draw.drawn.facts.functionTypes
            var expected = draw.expected
            if draw.options.hasRule == false {
                #expect(expected.typeEdges.isEmpty && expected.systemModules.isEmpty)
                expected.typeEdges = draw.facts.typeEdges
                expected.systemModules = draw.facts.systemModules
            }

            #expect(Self.parts(back) == Self.parts(draw.drawn.facts))
            #expect(Self.parts(expected) == Self.parts(draw.facts))
        }
    }
}
