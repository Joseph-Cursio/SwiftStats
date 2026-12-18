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
/// that the lookup of a primary record could take for another), the
/// cycles drawn whole (two tied on their first member, with one size or
/// two, one matched or merged under that key, a stale one, and one with a
/// one-sided member), and each counted module value that is one more than
/// its pairs (with no pair feeding it, and beside one that would explain
/// it but feeds another) an exact number of times; every draw's shuffle holds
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
        "`typeMention` OR-ed with `memberCase`": 65,
        "a attributeExtensionHead row": 223,
        "a attributeMember row": 232,
        "a attributeName item": 288,
        "a attributeName row": 315,
        "a attributePlain row": 220,
        "a attributeQualifier row": 238,
        "a attributeSignature row": 232,
        "a bare row": 232,
        "a buildConfiguration item": 487,
        "a caDirect difference beside unrelated pair items": 222,
        "a caDirect difference no pair feeds": 359,
        "a caTests difference beside unrelated pair items": 245,
        "a caTests difference no pair feeds": 385,
        "a ceAll difference beside unrelated pair items": 121,
        "a ceAll difference no pair feeds": 169,
        "a cePackage difference beside unrelated pair items": 222,
        "a cePackage difference no pair feeds": 347,
        "a conditional pair": 541,
        "a crossModule item": 592,
        "a crossModuleCycle item": 36,
        "a cycle matched across an overlap group": 103,
        "a cycles item": 536,
        "a edges item": 1_000,
        "a extensionHead row": 260,
        "a extensionPlacement item": 293,
        "a file-scoped owner's local placement": 142,
        "a file-scoped type": 987,
        "a free function's local pair": 50,
        "a identityShared item": 871,
        "a implicitMember row": 247,
        "a implicitMemberCase item": 51,
        "a implicitOnly item": 64,
        "a implicitOnly row": 244,
        "a inferredReceiver item": 120,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 218,
        "a local method's local placement": 98,
        "a local placement under extensionPlacement": 99,
        "a local twin": 538,
        "a local type's record left of its namesake's": 52,
        "a localTypePlacement item": 608,
        "a member row": 316,
        "a memberCase row": 254,
        "a merged syntax edge with mixed `aliasOnly`": 214,
        "a merged syntax edge with two positions": 144,
        "a mixedSites row": 213,
        "a modulePairs item": 961,
        "a moduleValues item": 992,
        "a nested function's local placement": 109,
        "a nested type in a group under its alias": 35,
        "a nestingFamily item": 300,
        "a noIndexValue item": 447,
        "a noSyntaxValue item": 540,
        "a one-sided member whose components differ": 56,
        "a ownerlessReferrer item": 83,
        "a plain row": 726,
        "a pluginTarget item": 742,
        "a qualifier OR-ed with a signature site": 55,
        "a qualifier row": 238,
        "a qualifierMember row": 246,
        "a qualifierReference item": 95,
        "a record not named as its type's path right of another type's": 38,
        "a record of a type's last name left of the type's": 44,
        "a reexport item": 415,
        "a referrer's rows of one line merged": 160,
        "a referrer's rows of two files merged": 289,
        "a referrer's unplaced row merged with a placed one": 125,
        "a referrers item": 1_000,
        "a row in both targets": 311,
        "a shared key": 969,
        "a shared-key cycle whose components differ": 203,
        "a signature row": 224,
        "a signatureExpression item": 154,
        "a stale syntax cycle": 87,
        "a system module": 967,
        "a systemModule item": 368,
        "a testModules item": 104,
        "a testScope item": 104,
        "a toolchain import": 273,
        "a typealiasExpansion item": 453,
        "a unclassified item": 997,
        "an attribute's name alone": 153,
        "an attribute's name beside a member": 59,
        "an attribute's name beside a plain mention": 63,
        "an attribute's name beside a qualifier": 65,
        "an attribute's name beside a signature": 55,
        "an attribute's name beside an extension's head": 63,
        "an attribute's name beside an implicit reference": 95,
        "an attributeName cycle": 53,
        "an attributeName edge": 288,
        "an attributeName referrer": 246,
        "an enclosing alias": 129,
        "an enclosing alias across modules": 41,
        "an extension's initial value's local placement": 102,
        "an extension's record left of its type's": 55,
        "an implicit edge with a plain mention": 207,
        "an index cycle over two syntax cycles": 100,
        "an initial value's local placement": 110,
        "an unplaced row merged with a placed one": 155,
        "one outermost name in two modules": 61,
        "rows of one line merged": 188,
        "rows of two files merged": 334,
        "rows of two masks merged": 231,
        "two local types of one path on one line": 46,
        "two same-side cycles of two sizes tied on the first member": 117,
        "two same-side cycles tied on the first member and size": 130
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
