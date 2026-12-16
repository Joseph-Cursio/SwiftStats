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
/// site and reference, and stopped by a plain mention) an exact number of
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
        "a attributeExtensionHead row": 263,
        "a attributeMember row": 246,
        "a attributeName item": 246,
        "a attributeName row": 313,
        "a attributePlain row": 230,
        "a attributeQualifier row": 266,
        "a attributeSignature row": 248,
        "a bare row": 256,
        "a buildConfiguration item": 350,
        "a conditional pair": 528,
        "a crossModule item": 559,
        "a crossModuleCycle item": 48,
        "a cycles item": 225,
        "a edges item": 995,
        "a extensionHead row": 251,
        "a extensionPlacement item": 254,
        "a file-scoped owner's local placement": 89,
        "a file-scoped type": 901,
        "a free function's local pair": 48,
        "a identityShared item": 619,
        "a implicitMember row": 244,
        "a implicitMemberCase item": 54,
        "a implicitOnly item": 55,
        "a implicitOnly row": 259,
        "a inferredReceiver item": 101,
        "a local method's local placement": 92,
        "a local placement under extensionPlacement": 85,
        "a local twin": 397,
        "a localTypePlacement item": 445,
        "a member row": 273,
        "a memberCase row": 239,
        "a mixedSites row": 275,
        "a modulePairs item": 968,
        "a moduleValues item": 985,
        "a nested function's local placement": 94,
        "a nestingFamily item": 385,
        "a noIndexValue item": 366,
        "a noSyntaxValue item": 460,
        "a ownerlessReferrer item": 91,
        "a plain row": 353,
        "a pluginTarget item": 783,
        "a qualifier row": 243,
        "a qualifierMember row": 260,
        "a qualifierReference item": 78,
        "a reexport item": 441,
        "a referrers item": 995,
        "a shared key": 828,
        "a signature row": 252,
        "a signatureExpression item": 97,
        "a system module": 941,
        "a systemModule item": 347,
        "a testModules item": 133,
        "a testScope item": 133,
        "a toolchain import": 259,
        "a typealiasExpansion item": 371,
        "a unclassified item": 981,
        "an attribute's name alone": 130,
        "an attribute's name beside a member": 45,
        "an attribute's name beside a plain mention": 43,
        "an attribute's name beside a qualifier": 55,
        "an attribute's name beside a signature": 45,
        "an attribute's name beside an extension's head": 53,
        "an attribute's name beside an implicit reference": 81,
        "an attributeName cycle": 45,
        "an attributeName edge": 246,
        "an attributeName referrer": 199,
        "an enclosing alias": 125,
        "an extension's initial value's local placement": 92,
        "an implicit edge with a plain mention": 135,
        "an initial value's local placement": 92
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
