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
/// differently), the type records that start on one line (each of five
/// that the lookup of a primary record could take for another), and the
/// cycles drawn whole (two tied on their first member, with one size or
/// two, one matched or merged under that key, a stale one, and one with a
/// one-sided member) an exact number of times; every draw's shuffle holds
/// the same members; and the draws' cycles are the SCCs their edges give,
/// but for the stale one. The counts hold under this engine's generator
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
        "`typeMention` OR-ed with `memberCase`": 52,
        "a attributeExtensionHead row": 219,
        "a attributeMember row": 258,
        "a attributeName item": 295,
        "a attributeName row": 283,
        "a attributePlain row": 232,
        "a attributeQualifier row": 244,
        "a attributeSignature row": 251,
        "a bare row": 248,
        "a buildConfiguration item": 492,
        "a conditional pair": 523,
        "a crossModule item": 576,
        "a crossModuleCycle item": 47,
        "a cycle matched across an overlap group": 124,
        "a cycles item": 536,
        "a edges item": 999,
        "a extensionHead row": 254,
        "a extensionPlacement item": 296,
        "a file-scoped owner's local placement": 114,
        "a file-scoped type": 989,
        "a free function's local pair": 57,
        "a identityShared item": 888,
        "a implicitMember row": 233,
        "a implicitMemberCase item": 63,
        "a implicitOnly item": 63,
        "a implicitOnly row": 246,
        "a inferredReceiver item": 91,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 221,
        "a local method's local placement": 95,
        "a local placement under extensionPlacement": 92,
        "a local twin": 484,
        "a local type's record left of its namesake's": 34,
        "a localTypePlacement item": 544,
        "a member row": 311,
        "a memberCase row": 241,
        "a merged syntax edge with mixed `aliasOnly`": 247,
        "a merged syntax edge with two positions": 160,
        "a mixedSites row": 255,
        "a modulePairs item": 965,
        "a moduleValues item": 981,
        "a nested function's local placement": 100,
        "a nested type in a group under its alias": 35,
        "a nestingFamily item": 317,
        "a noIndexValue item": 462,
        "a noSyntaxValue item": 562,
        "a one-sided member whose components differ": 44,
        "a ownerlessReferrer item": 90,
        "a plain row": 734,
        "a pluginTarget item": 753,
        "a qualifier OR-ed with a signature site": 66,
        "a qualifier row": 245,
        "a qualifierMember row": 255,
        "a qualifierReference item": 111,
        "a record not named as its type's path right of another type's": 31,
        "a record of a type's last name left of the type's": 41,
        "a reexport item": 403,
        "a referrer's rows of one line merged": 162,
        "a referrer's rows of two files merged": 271,
        "a referrer's unplaced row merged with a placed one": 139,
        "a referrers item": 999,
        "a row in both targets": 317,
        "a shared key": 971,
        "a shared-key cycle whose components differ": 227,
        "a signature row": 258,
        "a signatureExpression item": 186,
        "a stale syntax cycle": 100,
        "a system module": 952,
        "a systemModule item": 353,
        "a testModules item": 106,
        "a testScope item": 106,
        "a toolchain import": 281,
        "a typealiasExpansion item": 453,
        "a unclassified item": 993,
        "an attribute's name alone": 154,
        "an attribute's name beside a member": 78,
        "an attribute's name beside a plain mention": 85,
        "an attribute's name beside a qualifier": 69,
        "an attribute's name beside a signature": 64,
        "an attribute's name beside an extension's head": 55,
        "an attribute's name beside an implicit reference": 116,
        "an attributeName cycle": 48,
        "an attributeName edge": 295,
        "an attributeName referrer": 250,
        "an enclosing alias": 127,
        "an enclosing alias across modules": 37,
        "an extension's initial value's local placement": 107,
        "an extension's record left of its type's": 50,
        "an implicit edge with a plain mention": 198,
        "an index cycle over two syntax cycles": 103,
        "an initial value's local placement": 98,
        "an unplaced row merged with a placed one": 172,
        "one outermost name in two modules": 61,
        "rows of one line merged": 203,
        "rows of two files merged": 337,
        "rows of two masks merged": 257,
        "two local types of one path on one line": 45,
        "two same-side cycles of two sizes tied on the first member": 146,
        "two same-side cycles tied on the first member and size": 129
    ]

    /// Expects `drawn`'s syntax cycles to be its syntax edges' SCCs, and the
    /// stale cycle, which they never close, exactly when its shape is drawn;
    /// and its index cycles, by key, the `edge` rows' SCCs.
    static func checkCycles(of drawn: CrossCheckFactsGen.Drawn) {
        let facts = drawn.facts
        let stale = [CrossCheckFactsGen.yakPlace, CrossCheckFactsGen.zooPlace].map { CrossCheckFactsGen.pool[$0] }
        let isStale = drawn.added.form == .stale || drawn.added.form == .oneSided
        let closed = ReachabilityModel.components(
            nodes: facts.syntaxTypes.map(\.identity),
            edges: facts.syntaxEdges.map { ($0.source, $0.target) }
        )
        let expected = closed + (isStale ? [Set(stale)] : [])
        let rows = facts.typeEdges.filter { $0.mask.contains(.edge) }
        let keyed = ReachabilityModel.components(
            nodes: facts.indexTypes.map(CrossCheckKey.init),
            edges: rows.compactMap { row in row.source.map { ($0, row.target) } }
        )
        let numbered = Dictionary(grouping: facts.indexTypes.filter { $0.cycle != nil }, by: \.cycle)

        #expect(closed.contains(Set(stale)) == false)
        #expect(facts.syntaxCycles.count == expected.count)
        #expect(Set(facts.syntaxCycles.map(Set.init)) == Set(expected))
        #expect(numbered.count == keyed.count)
        #expect(Set(numbered.values.map { Set($0.map(CrossCheckKey.init)) }) == Set(keyed))
    }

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

    @Test("each draw's shuffle holds the same members, and its cycles are its edges' SCCs but for a stale one")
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
            Self.checkCycles(of: drawn)
        }
    }
}
