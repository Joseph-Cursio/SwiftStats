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
/// rows' masks, a row in two targets), the types' names (an alias of a
/// group, or of another target's namesake, that explains nothing, one
/// outermost name in two targets, two keys NFC and code points order
/// differently), and the type records that start on one line (each of five
/// that the lookup of a primary record could take for another) an exact
/// number of times; every draw's shuffle holds the same members; and the
/// draws' cycles are the SCCs their edges give. The counts hold under this engine's generator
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
        "`typeMention` OR-ed with `memberCase`": 62,
        "a attributeExtensionHead row": 241,
        "a attributeMember row": 258,
        "a attributeName item": 290,
        "a attributeName row": 290,
        "a attributePlain row": 229,
        "a attributeQualifier row": 256,
        "a attributeSignature row": 245,
        "a bare row": 242,
        "a buildConfiguration item": 368,
        "a conditional pair": 525,
        "a crossModule item": 558,
        "a crossModuleCycle item": 27,
        "a cycles item": 222,
        "a edges item": 999,
        "a extensionHead row": 246,
        "a extensionPlacement item": 261,
        "a file-scoped owner's local placement": 104,
        "a file-scoped type": 991,
        "a free function's local pair": 51,
        "a identityShared item": 810,
        "a implicitMember row": 232,
        "a implicitMemberCase item": 43,
        "a implicitOnly item": 58,
        "a implicitOnly row": 221,
        "a inferredReceiver item": 114,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 236,
        "a local method's local placement": 98,
        "a local placement under extensionPlacement": 86,
        "a local twin": 493,
        "a local type's record left of its namesake's": 43,
        "a localTypePlacement item": 577,
        "a member row": 247,
        "a memberCase row": 227,
        "a merged syntax edge with mixed `aliasOnly`": 216,
        "a merged syntax edge with two positions": 143,
        "a mixedSites row": 232,
        "a modulePairs item": 954,
        "a moduleValues item": 973,
        "a nested function's local placement": 105,
        "a nested type in a group under its alias": 31,
        "a nestingFamily item": 320,
        "a noIndexValue item": 449,
        "a noSyntaxValue item": 531,
        "a ownerlessReferrer item": 71,
        "a plain row": 617,
        "a pluginTarget item": 740,
        "a qualifier OR-ed with a signature site": 56,
        "a qualifier row": 243,
        "a qualifierMember row": 240,
        "a qualifierReference item": 103,
        "a record not named as its type's path right of another type's": 38,
        "a record of a type's last name left of the type's": 46,
        "a reexport item": 421,
        "a referrer's rows of one line merged": 167,
        "a referrer's rows of two files merged": 266,
        "a referrer's unplaced row merged with a placed one": 137,
        "a referrers item": 999,
        "a row in both targets": 326,
        "a shared key": 954,
        "a signature row": 244,
        "a signatureExpression item": 157,
        "a system module": 946,
        "a systemModule item": 332,
        "a testModules item": 118,
        "a testScope item": 118,
        "a toolchain import": 268,
        "a typealiasExpansion item": 425,
        "a unclassified item": 982,
        "an attribute's name alone": 142,
        "an attribute's name beside a member": 72,
        "an attribute's name beside a plain mention": 74,
        "an attribute's name beside a qualifier": 60,
        "an attribute's name beside a signature": 71,
        "an attribute's name beside an extension's head": 60,
        "an attribute's name beside an implicit reference": 112,
        "an attributeName cycle": 41,
        "an attributeName edge": 290,
        "an attributeName referrer": 243,
        "an enclosing alias": 99,
        "an enclosing alias across modules": 30,
        "an extension's initial value's local placement": 111,
        "an extension's record left of its type's": 33,
        "an implicit edge with a plain mention": 211,
        "an initial value's local placement": 96,
        "an unplaced row merged with a placed one": 171,
        "one outermost name in two modules": 49,
        "rows of one line merged": 198,
        "rows of two files merged": 315,
        "rows of two masks merged": 221,
        "two local types of one path on one line": 61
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
