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
/// edge from two places, the later stored first, or with mixed alias flags)
/// and the one both sides hold, and the mixed masks (an
/// enum case beside a plain mention, a signature beside a qualifier, two
/// rows' masks, a row in two targets), the types' names (an alias of a
/// group, or of another target's namesake, that explains nothing, one
/// outermost name in two targets, two keys NFC and code points order
/// differently), the type records that start on one line (each of five
/// that the lookup of a primary record could take for another), the
/// cycles drawn whole (two tied on their first member, with one size or
/// two, one matched or merged under that key, a chain of four, a stale one,
/// and one with a one-sided member), the local types whose owner is easily mistaken (one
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
        "`typeMention` OR-ed with `memberCase`": 54,
        "a `localTo` endpoint": 997,
        "a `sharedBy` endpoint": 976,
        "a attributeExtensionHead row": 240,
        "a attributeMember row": 235,
        "a attributeName item": 255,
        "a attributeName row": 285,
        "a attributePlain row": 216,
        "a attributeQualifier row": 254,
        "a attributeSignature row": 239,
        "a bare row": 217,
        "a buildConfiguration item": 578,
        "a caDirect difference beside unrelated pair items": 229,
        "a caDirect difference no pair feeds": 369,
        "a caTests difference beside unrelated pair items": 203,
        "a caTests difference no pair feeds": 373,
        "a ceAll difference beside unrelated pair items": 97,
        "a ceAll difference no pair feeds": 155,
        "a cePackage difference beside unrelated pair items": 207,
        "a cePackage difference no pair feeds": 338,
        "a conditional pair": 543,
        "a container row": 120,
        "a crossModule item": 592,
        "a crossModuleCycle item": 42,
        "a cycle matched across an overlap group": 122,
        "a cycles item": 642,
        "a edges item": 1_000,
        "a extensionHead row": 232,
        "a extensionPlacement item": 299,
        "a file-scoped owner's local placement": 123,
        "a file-scoped type": 991,
        "a free function's local pair": 44,
        "a identityShared item": 953,
        "a implicitMember row": 241,
        "a implicitMemberCase item": 52,
        "a implicitOnly item": 50,
        "a implicitOnly row": 239,
        "a inferredReceiver item": 311,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 381,
        "a key decided past its first part": 997,
        "a local method's local placement": 95,
        "a local placement under extensionPlacement": 103,
        "a local twin": 514,
        "a local type in a record no key stands on": 42,
        "a local type in a record two keys stand on": 63,
        "a local type in a record two keys stand on, in a method's nested function": 70,
        "a local type in an extension named as another local type": 76,
        "a local type in an extension of another target's type": 55,
        "a local type in an extension of the file-scoped one of two namesakes": 49,
        "a local type's record left of its namesake's": 37,
        "a localTypePlacement item": 599,
        "a member row": 582,
        "a memberCase row": 239,
        "a merge under a shared key": 491,
        "a merged edge both sides hold": 96,
        "a merged syntax edge whose first edge is in a later file": 79,
        "a merged syntax edge whose first edge is on a later line of one file": 89,
        "a merged syntax edge with mixed `aliasOnly`": 485,
        "a merged syntax edge with two positions": 324,
        "a mixedSites row": 258,
        "a modulePairs item": 943,
        "a moduleValues item": 989,
        "a nested function's local placement": 105,
        "a nested type in a group under its alias": 38,
        "a nestingFamily item": 312,
        "a noIndexValue item": 488,
        "a noSyntaxValue item": 582,
        "a one-sided member whose components differ": 42,
        "a ownerlessReferrer item": 78,
        "a package edge to a target with no Swift source": 195,
        "a plain row": 836,
        "a pluginTarget item": 734,
        "a qualifier OR-ed with a signature site": 61,
        "a qualifier row": 219,
        "a qualifierMember row": 233,
        "a qualifierReference item": 90,
        "a record not named as its type's path right of another type's": 39,
        "a record of a type's last name left of the type's": 58,
        "a reexport item": 412,
        "a referrer's rows of one line merged": 159,
        "a referrer's rows of two files merged": 284,
        "a referrer's unplaced row merged with a placed one": 123,
        "a referrers item": 1_000,
        "a row in both targets": 327,
        "a shared key": 997,
        "a shared-key cycle whose components differ": 243,
        "a signature row": 222,
        "a signatureExpression item": 146,
        "a stale syntax cycle": 68,
        "a system module": 954,
        "a systemModule item": 285,
        "a test-scope split": 227,
        "a testModules item": 227,
        "a testModules item with an edge between the target's own types": 123,
        "a testScope item": 227,
        "a toolchain import": 196,
        "a typealiasExpansion item": 507,
        "a unclassified item": 998,
        "an agreed edge": 419,
        "an agreed module pair": 98,
        "an agreed referrer": 399,
        "an attribute's name alone": 123,
        "an attribute's name beside a member": 58,
        "an attribute's name beside a plain mention": 64,
        "an attribute's name beside a qualifier": 65,
        "an attribute's name beside a signature": 59,
        "an attribute's name beside an extension's head": 53,
        "an attribute's name beside an implicit reference": 91,
        "an attributeName cycle": 40,
        "an attributeName edge": 255,
        "an attributeName referrer": 212,
        "an enclosing alias": 123,
        "an enclosing alias across modules": 33,
        "an excluded pair": 558,
        "an excluded pair to `Swift`": 194,
        "an excluded pair to `_Concurrency`": 219,
        "an excluded pair to `_StringProcessing`": 217,
        "an excluded self pair": 131,
        "an extension's initial value's local placement": 99,
        "an extension's record left of its type's": 37,
        "an implicit edge with a plain mention": 208,
        "an index cycle over two syntax cycles": 121,
        "an initial value's local placement": 95,
        "an overlap group whose ends share no member": 129,
        "an unplaced row merged with a placed one": 141,
        "items of every family": 132,
        "one outermost name in two modules": 65,
        "rows of one line merged": 188,
        "rows of two files merged": 332,
        "rows of two masks merged": 215,
        "two items of one family, kind and side": 999,
        "two local types of one path on one line": 45,
        "two same-side cycles of two sizes tied on the first member": 139,
        "two same-side cycles tied on the first member and size": 157
    ]

    /// How many of the thousand draws with an index run reach each label.
    static let runCensus: [String: Int] = [
        "a container row": 96,
        "a cycles item on the index side": 334,
        "a cycles item on the syntax side": 435,
        "a edges item on the index side": 756,
        "a edges item on the syntax side": 761,
        "a modulePairs item on the index side": 627,
        "a modulePairs item on the syntax side": 557,
        "a moduleValues item on no side": 756,
        "a notCompared block": 239,
        "a referrers item on the index side": 756,
        "a referrers item on the syntax side": 761,
        "a testModules item on the syntax side": 166,
        "index run absent": 38,
        "index run failed": 46,
        "index run indexPredatesM7b": 30,
        "index run noIndexRows": 48,
        "index run predatesM7": 39,
        "index run ran": 761,
        "index run skipped": 38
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
