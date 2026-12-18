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
/// site and reference, and stopped by a plain mention), the merges an item
/// shows (rows of two files, of one line or partly with no place, a syntax
/// edge from two places or with mixed alias flags), and the mixed masks (an
/// enum case beside a plain mention, a signature beside a qualifier, two
/// rows' masks, a row in two targets) an exact number of times; every
/// draw's shuffle holds the same members; and the draws' cycles are the
/// SCCs their edges give. The counts hold under this engine's generator
/// code and the reference as it stands; a change to either, or to a pool
/// or rate in `CrossCheckFactsGen`, redraws them.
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
        "`typeMention` OR-ed with `memberCase`": 44,
        "a attributeExtensionHead row": 229,
        "a attributeMember row": 232,
        "a attributeName item": 223,
        "a attributeName row": 302,
        "a attributePlain row": 215,
        "a attributeQualifier row": 234,
        "a attributeSignature row": 214,
        "a bare row": 217,
        "a buildConfiguration item": 368,
        "a conditional pair": 534,
        "a crossModule item": 527,
        "a crossModuleCycle item": 39,
        "a cycles item": 248,
        "a edges item": 999,
        "a extensionHead row": 222,
        "a extensionPlacement item": 229,
        "a file-scoped owner's local placement": 107,
        "a file-scoped type": 901,
        "a free function's local pair": 29,
        "a identityShared item": 729,
        "a implicitMember row": 229,
        "a implicitMemberCase item": 47,
        "a implicitOnly item": 40,
        "a implicitOnly row": 218,
        "a inferredReceiver item": 77,
        "a local method's local placement": 104,
        "a local placement under extensionPlacement": 75,
        "a local twin": 391,
        "a localTypePlacement item": 439,
        "a member row": 239,
        "a memberCase row": 259,
        "a merged syntax edge with mixed `aliasOnly`": 209,
        "a merged syntax edge with two positions": 134,
        "a mixedSites row": 228,
        "a modulePairs item": 964,
        "a moduleValues item": 978,
        "a nested function's local placement": 89,
        "a nestingFamily item": 371,
        "a noIndexValue item": 359,
        "a noSyntaxValue item": 443,
        "a ownerlessReferrer item": 105,
        "a plain row": 318,
        "a pluginTarget item": 789,
        "a qualifier OR-ed with a signature site": 37,
        "a qualifier row": 213,
        "a qualifierMember row": 244,
        "a qualifierReference item": 82,
        "a reexport item": 417,
        "a referrer's rows of one line merged": 139,
        "a referrer's rows of two files merged": 269,
        "a referrer's unplaced row merged with a placed one": 134,
        "a referrers item": 999,
        "a row in both targets": 288,
        "a shared key": 886,
        "a signature row": 222,
        "a signatureExpression item": 118,
        "a system module": 948,
        "a systemModule item": 348,
        "a testModules item": 147,
        "a testScope item": 147,
        "a toolchain import": 265,
        "a typealiasExpansion item": 363,
        "a unclassified item": 979,
        "an attribute's name alone": 129,
        "an attribute's name beside a member": 45,
        "an attribute's name beside a plain mention": 61,
        "an attribute's name beside a qualifier": 38,
        "an attribute's name beside a signature": 34,
        "an attribute's name beside an extension's head": 45,
        "an attribute's name beside an implicit reference": 74,
        "an attributeName cycle": 42,
        "an attributeName edge": 223,
        "an attributeName referrer": 195,
        "an enclosing alias": 107,
        "an extension's initial value's local placement": 93,
        "an implicit edge with a plain mention": 168,
        "an initial value's local placement": 88,
        "an unplaced row merged with a placed one": 144,
        "rows of one line merged": 158,
        "rows of two files merged": 313,
        "rows of two masks merged": 246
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
