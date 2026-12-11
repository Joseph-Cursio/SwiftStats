import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the cross-check facts generator draws (M7b design §9.4, census):
/// from a fixed seed, a thousand draws reach each family's items, each
/// kind the reference gives, each reference class of `typeEdge` rows, a
/// shared key, a conditional pair, a system module, the cases step 7's
/// review added (an implicit edge with a plain mention, a file-scoped
/// type, an enclosing alias, a toolchain import), step 11's (rule 13's
/// syntax-side twin, a free function's local pair), step 11's review's
/// and the audit's (each local type reaching one of rule 13's owner steps
/// through that step, a local placement rule 11 takes first) an exact
/// number of times; every draw's
/// shuffle holds the same members; and the draws' cycles are the SCCs
/// their edges give. The counts hold under this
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
        "a bare row": 368,
        "a buildConfiguration item": 379,
        "a conditional pair": 556,
        "a crossModule item": 521,
        "a crossModuleCycle item": 40,
        "a cycles item": 158,
        "a edges item": 995,
        "a extensionHead row": 395,
        "a extensionPlacement item": 244,
        "a file-scoped owner's local placement": 104,
        "a file-scoped type": 911,
        "a free function's local pair": 38,
        "a identityShared item": 633,
        "a implicitMember row": 383,
        "a implicitMemberCase item": 76,
        "a implicitOnly item": 109,
        "a implicitOnly row": 369,
        "a inferredReceiver item": 134,
        "a local method's local placement": 81,
        "a local placement under extensionPlacement": 87,
        "a local twin": 398,
        "a localTypePlacement item": 436,
        "a member row": 384,
        "a memberCase row": 366,
        "a mixedSites row": 364,
        "a modulePairs item": 956,
        "a moduleValues item": 979,
        "a nested function's local placement": 81,
        "a nestingFamily item": 393,
        "a noIndexValue item": 328,
        "a noSyntaxValue item": 440,
        "a ownerlessReferrer item": 103,
        "a plain row": 364,
        "a pluginTarget item": 771,
        "a qualifier row": 375,
        "a qualifierMember row": 346,
        "a qualifierReference item": 139,
        "a reexport item": 390,
        "a referrers item": 996,
        "a shared key": 838,
        "a signature row": 335,
        "a signatureExpression item": 148,
        "a system module": 948,
        "a systemModule item": 362,
        "a testModules item": 141,
        "a testScope item": 141,
        "a toolchain import": 272,
        "a typealiasExpansion item": 370,
        "a unclassified item": 977,
        "an enclosing alias": 102,
        "an extension's initial value's local placement": 96,
        "an implicit edge with a plain mention": 117,
        "an initial value's local placement": 90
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
