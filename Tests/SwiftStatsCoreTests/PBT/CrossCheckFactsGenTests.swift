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
/// one-sided member), the local types whose owner is easily mistaken (one
/// label for each way rule 13 could give it to a wrong type), each
/// counted module value that is one more than its pairs (with no pair
/// feeding it, and beside one that would explain it but feeds another),
/// a test target's edge between its own types, each kind of syntax pair
/// left out of the comparison, and what the items' order, their fields,
/// the sets and the summaries need (two items only their keys order, a type
/// whose key is shared or local, a container's referrer, members both sides
/// hold) an exact number of times; every draw's shuffle holds the same
/// members; and the draws' cycles are the SCCs their edges give, but for
/// the stale one. The facts with an index run have a census of their own
/// (`CrossCheckFactsGenTests+Run`), and `CrossCheckFactsGenTests+Floors`
/// checks the counts against the runs that rely on them. The counts hold
/// under this engine's generator code and the reference as it stands; a
/// change to either, or to a pool or rate in `CrossCheckFactsGen`, redraws
/// them.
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
        "`typeMention` OR-ed with `memberCase`": 75,
        "a `localTo` endpoint": 999,
        "a `sharedBy` endpoint": 897,
        "a attributeExtensionHead row": 246,
        "a attributeMember row": 237,
        "a attributeName item": 294,
        "a attributeName row": 306,
        "a attributePlain row": 265,
        "a attributeQualifier row": 210,
        "a attributeSignature row": 224,
        "a bare row": 223,
        "a buildConfiguration item": 533,
        "a caDirect difference beside unrelated pair items": 208,
        "a caDirect difference no pair feeds": 371,
        "a caTests difference beside unrelated pair items": 231,
        "a caTests difference no pair feeds": 390,
        "a ceAll difference beside unrelated pair items": 128,
        "a ceAll difference no pair feeds": 179,
        "a cePackage difference beside unrelated pair items": 216,
        "a cePackage difference no pair feeds": 365,
        "a conditional pair": 549,
        "a container row": 116,
        "a crossModule item": 592,
        "a crossModuleCycle item": 39,
        "a cycle matched across an overlap group": 103,
        "a cycles item": 520,
        "a edges item": 1_000,
        "a extensionHead row": 224,
        "a extensionPlacement item": 315,
        "a file-scoped owner's local placement": 95,
        "a file-scoped type": 994,
        "a free function's local pair": 63,
        "a identityShared item": 860,
        "a implicitMember row": 227,
        "a implicitMemberCase item": 46,
        "a implicitOnly item": 68,
        "a implicitOnly row": 229,
        "a inferredReceiver item": 221,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 237,
        "a key decided past its first part": 996,
        "a local method's local placement": 108,
        "a local placement under extensionPlacement": 107,
        "a local twin": 536,
        "a local type in a record no key stands on": 52,
        "a local type in a record two keys stand on": 55,
        "a local type in a record two keys stand on, in a method's nested function": 81,
        "a local type in an extension named as another local type": 57,
        "a local type in an extension of another target's type": 74,
        "a local type in an extension of the file-scoped one of two namesakes": 74,
        "a local type's record left of its namesake's": 38,
        "a localTypePlacement item": 596,
        "a member row": 488,
        "a memberCase row": 234,
        "a merge under a shared key": 218,
        "a merged syntax edge with mixed `aliasOnly`": 215,
        "a merged syntax edge with two positions": 152,
        "a mixedSites row": 236,
        "a modulePairs item": 964,
        "a moduleValues item": 996,
        "a nested function's local placement": 89,
        "a nested type in a group under its alias": 46,
        "a nestingFamily item": 328,
        "a noIndexValue item": 480,
        "a noSyntaxValue item": 607,
        "a one-sided member whose components differ": 40,
        "a ownerlessReferrer item": 82,
        "a plain row": 784,
        "a pluginTarget item": 710,
        "a qualifier OR-ed with a signature site": 80,
        "a qualifier row": 189,
        "a qualifierMember row": 245,
        "a qualifierReference item": 92,
        "a record not named as its type's path right of another type's": 29,
        "a record of a type's last name left of the type's": 46,
        "a reexport item": 458,
        "a referrer's rows of one line merged": 162,
        "a referrer's rows of two files merged": 264,
        "a referrer's unplaced row merged with a placed one": 136,
        "a referrers item": 1_000,
        "a row in both targets": 307,
        "a shared key": 970,
        "a shared-key cycle whose components differ": 213,
        "a signature row": 220,
        "a signatureExpression item": 185,
        "a stale syntax cycle": 81,
        "a system module": 950,
        "a systemModule item": 329,
        "a test-scope split": 212,
        "a testModules item": 214,
        "a testModules item with an edge between the target's own types": 116,
        "a testScope item": 214,
        "a toolchain import": 236,
        "a typealiasExpansion item": 412,
        "a unclassified item": 992,
        "an agreed edge": 295,
        "an agreed module pair": 103,
        "an agreed referrer": 289,
        "an attribute's name alone": 160,
        "an attribute's name beside a member": 78,
        "an attribute's name beside a plain mention": 82,
        "an attribute's name beside a qualifier": 55,
        "an attribute's name beside a signature": 70,
        "an attribute's name beside an extension's head": 53,
        "an attribute's name beside an implicit reference": 112,
        "an attributeName cycle": 47,
        "an attributeName edge": 294,
        "an attributeName referrer": 242,
        "an enclosing alias": 110,
        "an enclosing alias across modules": 31,
        "an excluded pair": 583,
        "an excluded pair to `Swift`": 234,
        "an excluded pair to `_Concurrency`": 214,
        "an excluded pair to `_StringProcessing`": 211,
        "an excluded self pair": 145,
        "an extension's initial value's local placement": 107,
        "an extension's record left of its type's": 36,
        "an implicit edge with a plain mention": 207,
        "an index cycle over two syntax cycles": 110,
        "an initial value's local placement": 108,
        "an unplaced row merged with a placed one": 184,
        "items of every family": 113,
        "one outermost name in two modules": 65,
        "rows of one line merged": 181,
        "rows of two files merged": 307,
        "rows of two masks merged": 233,
        "two items of one family, kind and side": 997,
        "two local types of one path on one line": 47,
        "two same-side cycles of two sizes tied on the first member": 124,
        "two same-side cycles tied on the first member and size": 137
    ]

    /// How many of the thousand draws with an index run reach each label.
    static let runCensus: [String: Int] = [
        "a cycles item on the index side": 248,
        "a cycles item on the syntax side": 306,
        "a edges item on the index side": 720,
        "a edges item on the syntax side": 724,
        "a modulePairs item on the index side": 596,
        "a modulePairs item on the syntax side": 545,
        "a moduleValues item on no side": 721,
        "a notCompared block": 274,
        "a referrers item on the index side": 718,
        "a referrers item on the syntax side": 724,
        "a testModules item on the syntax side": 168,
        "index run absent": 58,
        "index run failed": 52,
        "index run indexPredatesM7b": 36,
        "index run noIndexRows": 36,
        "index run predatesM7": 43,
        "index run ran": 726,
        "index run skipped": 49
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
