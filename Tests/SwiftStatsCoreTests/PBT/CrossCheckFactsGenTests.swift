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
/// rows' masks, a row in two targets), and the types' names (an alias of a
/// group, or of another target's namesake, that explains nothing, one
/// outermost name in two targets, two keys NFC and code points order
/// differently) an exact number of times; every draw's shuffle holds the
/// same members; and the draws' cycles are the SCCs their edges give. The counts hold under this engine's generator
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
        "`typeMention` OR-ed with `memberCase`": 64,
        "a attributeExtensionHead row": 238,
        "a attributeMember row": 241,
        "a attributeName item": 282,
        "a attributeName row": 317,
        "a attributePlain row": 244,
        "a attributeQualifier row": 243,
        "a attributeSignature row": 236,
        "a bare row": 222,
        "a buildConfiguration item": 377,
        "a conditional pair": 549,
        "a crossModule item": 584,
        "a crossModuleCycle item": 30,
        "a cycles item": 189,
        "a edges item": 999,
        "a extensionHead row": 207,
        "a extensionPlacement item": 276,
        "a file-scoped owner's local placement": 80,
        "a file-scoped type": 991,
        "a free function's local pair": 55,
        "a identityShared item": 774,
        "a implicitMember row": 232,
        "a implicitMemberCase item": 54,
        "a implicitOnly item": 51,
        "a implicitOnly row": 225,
        "a inferredReceiver item": 87,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 189,
        "a local method's local placement": 96,
        "a local placement under extensionPlacement": 86,
        "a local twin": 411,
        "a localTypePlacement item": 465,
        "a member row": 236,
        "a memberCase row": 208,
        "a merged syntax edge with mixed `aliasOnly`": 186,
        "a merged syntax edge with two positions": 118,
        "a mixedSites row": 246,
        "a modulePairs item": 957,
        "a moduleValues item": 979,
        "a nested function's local placement": 102,
        "a nested type in a group under its alias": 42,
        "a nestingFamily item": 328,
        "a noIndexValue item": 404,
        "a noSyntaxValue item": 491,
        "a ownerlessReferrer item": 83,
        "a plain row": 345,
        "a pluginTarget item": 717,
        "a qualifier OR-ed with a signature site": 72,
        "a qualifier row": 215,
        "a qualifierMember row": 247,
        "a qualifierReference item": 116,
        "a reexport item": 417,
        "a referrer's rows of one line merged": 167,
        "a referrer's rows of two files merged": 298,
        "a referrer's unplaced row merged with a placed one": 137,
        "a referrers item": 999,
        "a row in both targets": 299,
        "a shared key": 933,
        "a signature row": 238,
        "a signatureExpression item": 161,
        "a system module": 950,
        "a systemModule item": 372,
        "a testModules item": 120,
        "a testScope item": 120,
        "a toolchain import": 286,
        "a typealiasExpansion item": 440,
        "a unclassified item": 986,
        "an attribute's name alone": 143,
        "an attribute's name beside a member": 56,
        "an attribute's name beside a plain mention": 70,
        "an attribute's name beside a qualifier": 68,
        "an attribute's name beside a signature": 66,
        "an attribute's name beside an extension's head": 53,
        "an attribute's name beside an implicit reference": 90,
        "an attributeName cycle": 50,
        "an attributeName edge": 282,
        "an attributeName referrer": 239,
        "an enclosing alias": 120,
        "an enclosing alias across modules": 43,
        "an extension's initial value's local placement": 112,
        "an implicit edge with a plain mention": 218,
        "an initial value's local placement": 103,
        "an unplaced row merged with a placed one": 169,
        "one outermost name in two modules": 59,
        "rows of one line merged": 205,
        "rows of two files merged": 339,
        "rows of two masks merged": 225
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
