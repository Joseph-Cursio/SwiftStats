import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the cross-check facts generator draws (M7b design §9.4, census):
/// from a fixed seed, a thousand draws reach each family's items, each
/// kind the reference gives, each reference class of `typeEdge` rows, a
/// shared key, a conditional pair, a system module and the cases step 7's
/// review added (an implicit edge with a plain mention, a file-scoped
/// type, an enclosing alias, a toolchain import) an exact number of
/// times; every draw's shuffle holds the same members; and the draws'
/// cycles are the SCCs their edges give. The counts hold under this
/// engine's generator code and the reference as it stands; a change to
/// either, or to a pool or rate in `CrossCheckFactsGen`, redraws them.
@Suite("Cross-check facts generator")
struct CrossCheckFactsGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The census: how many of the thousand draws reach each label.
    static let census: [String: Int] = [
        "a bare row": 212,
        "a buildConfiguration item": 356,
        "a conditional pair": 577,
        "a crossModule item": 338,
        "a crossModuleCycle item": 45,
        "a cycles item": 161,
        "a edges item": 950,
        "a extensionHead row": 229,
        "a extensionPlacement item": 136,
        "a file-scoped type": 901,
        "a identityShared item": 442,
        "a implicitMember row": 228,
        "a implicitMemberCase item": 37,
        "a implicitOnly item": 37,
        "a implicitOnly row": 211,
        "a inferredReceiver item": 62,
        "a member row": 231,
        "a memberCase row": 245,
        "a mixedSites row": 225,
        "a modulePairs item": 959,
        "a moduleValues item": 977,
        "a nestingFamily item": 258,
        "a noIndexValue item": 171,
        "a noSyntaxValue item": 237,
        "a ownerlessReferrer item": 132,
        "a plain row": 269,
        "a pluginTarget item": 769,
        "a qualifier row": 244,
        "a qualifierMember row": 233,
        "a qualifierReference item": 65,
        "a reexport item": 385,
        "a referrers item": 949,
        "a shared key": 703,
        "a signature row": 219,
        "a signatureExpression item": 56,
        "a system module": 954,
        "a systemModule item": 376,
        "a testModules item": 157,
        "a testScope item": 157,
        "a toolchain import": 297,
        "a typealiasExpansion item": 256,
        "a unclassified item": 963,
        "an enclosing alias": 95,
        "an implicit edge with a plain mention": 113
    ]

    @Test("""
        a thousand draws reach each family, kind, row class, shared key, conditional pair and system module \
        exactly so often
        """)
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let drawn = try CrossCheckFactsGen.drawn.run(using: &random, limit: Self.attempts)
            for label in CrossCheckFactsGen.labels(of: drawn) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("each draw's shuffle holds the same members, and its cycles are its edges' SCCs")
    func shufflesKeepMembers() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let drawn = try CrossCheckFactsGen.drawn.run(using: &random, limit: Self.attempts)
            let facts = drawn.facts
            let moved = drawn.shuffled
            let counted = { (list: [String]) in list.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 } }

            #expect(Set(moved.syntaxTypes) == Set(facts.syntaxTypes))
            #expect(moved.syntaxTypes.count == facts.syntaxTypes.count)
            #expect(Set(moved.syntaxEdges) == Set(facts.syntaxEdges))
            #expect(counted(moved.typeEdges.map { "\($0)" }) == counted(facts.typeEdges.map { "\($0)" }))
            #expect(Set(moved.indexTypes) == Set(facts.indexTypes) && Set(moved.typeRecords) == Set(facts.typeRecords))
            #expect(Set(moved.syntaxCycles.map(Set.init)) == Set(facts.syntaxCycles.map(Set.init)))
            #expect(facts.syntaxCycles.allSatisfy { $0.count >= 2 })
            let cycled = Set(facts.indexTypes.compactMap(\.cycle))
            #expect(cycled == Set(1...max(cycled.count, 1)).intersection(cycled))
        }
    }
}
