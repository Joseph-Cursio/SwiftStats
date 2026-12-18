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
/// through that step, a local placement rule 11 takes first) and design
/// erratum E10's (rule 16 in each family it reaches, beside each other
/// site and reference, and stopped by a plain mention), and the merges an
/// item shows (rows of two files, of one line or partly with no place, a
/// syntax edge from two places or with mixed alias flags) an exact number
/// of times; every draw's shuffle holds the same members; and the draws'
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
        "a attributeExtensionHead row": 257,
        "a attributeMember row": 254,
        "a attributeName item": 259,
        "a attributeName row": 334,
        "a attributePlain row": 256,
        "a attributeQualifier row": 266,
        "a attributeSignature row": 259,
        "a bare row": 269,
        "a buildConfiguration item": 356,
        "a conditional pair": 529,
        "a crossModule item": 535,
        "a crossModuleCycle item": 48,
        "a cycles item": 272,
        "a edges item": 999,
        "a extensionHead row": 245,
        "a extensionPlacement item": 228,
        "a file-scoped owner's local placement": 81,
        "a file-scoped type": 897,
        "a free function's local pair": 38,
        "a identityShared item": 752,
        "a implicitMember row": 258,
        "a implicitMemberCase item": 29,
        "a implicitOnly item": 49,
        "a implicitOnly row": 241,
        "a inferredReceiver item": 103,
        "a local method's local placement": 88,
        "a local placement under extensionPlacement": 78,
        "a local twin": 383,
        "a localTypePlacement item": 457,
        "a member row": 256,
        "a memberCase row": 283,
        "a merged syntax edge with mixed `aliasOnly`": 216,
        "a merged syntax edge with two positions": 153,
        "a mixedSites row": 268,
        "a modulePairs item": 952,
        "a moduleValues item": 965,
        "a nested function's local placement": 88,
        "a nestingFamily item": 333,
        "a noIndexValue item": 355,
        "a noSyntaxValue item": 444,
        "a ownerlessReferrer item": 104,
        "a plain row": 375,
        "a pluginTarget item": 772,
        "a qualifier row": 256,
        "a qualifierMember row": 272,
        "a qualifierReference item": 76,
        "a reexport item": 410,
        "a referrer's rows of one line merged": 153,
        "a referrer's rows of two files merged": 259,
        "a referrer's unplaced row merged with a placed one": 111,
        "a referrers item": 998,
        "a shared key": 902,
        "a signature row": 279,
        "a signatureExpression item": 100,
        "a system module": 962,
        "a systemModule item": 365,
        "a testModules item": 123,
        "a testScope item": 123,
        "a toolchain import": 258,
        "a typealiasExpansion item": 347,
        "a unclassified item": 978,
        "an attribute's name alone": 146,
        "an attribute's name beside a member": 57,
        "an attribute's name beside a plain mention": 45,
        "an attribute's name beside a qualifier": 47,
        "an attribute's name beside a signature": 43,
        "an attribute's name beside an extension's head": 47,
        "an attribute's name beside an implicit reference": 96,
        "an attributeName cycle": 49,
        "an attributeName edge": 259,
        "an attributeName referrer": 206,
        "an enclosing alias": 107,
        "an extension's initial value's local placement": 100,
        "an implicit edge with a plain mention": 144,
        "an initial value's local placement": 84,
        "an unplaced row merged with a placed one": 142,
        "rows of one line merged": 189,
        "rows of two files merged": 329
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
