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
/// differently), a key held in two spellings (and one edge merged from
/// both), a container held in two, the type records that start on one line (each of five that the
/// lookup of a primary record could take for another), the cycles drawn
/// whole (two tied on their first member, with one size or two, one matched
/// or merged under that key, a chain of four, a stale one, and one with a
/// one-sided member), the local types whose owner is easily mistaken (one
/// label for each way rule 13 could give it to a wrong type), a `package`
/// edge to a target with no Swift source, each counted module value that is one more than its pairs (with no pair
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
        "`typeMention` OR-ed with `memberCase`": 39,
        "a `localTo` endpoint": 999,
        "a `sharedBy` endpoint": 991,
        "a attributeExtensionHead row": 232,
        "a attributeMember row": 244,
        "a attributeName item": 239,
        "a attributeName row": 318,
        "a attributePlain row": 222,
        "a attributeQualifier row": 241,
        "a attributeSignature row": 234,
        "a bare row": 235,
        "a buildConfiguration item": 718,
        "a caDirect difference beside unrelated pair items": 219,
        "a caDirect difference no pair feeds": 376,
        "a caTests difference beside unrelated pair items": 234,
        "a caTests difference no pair feeds": 432,
        "a ceAll difference beside unrelated pair items": 124,
        "a ceAll difference no pair feeds": 186,
        "a cePackage difference beside unrelated pair items": 213,
        "a cePackage difference no pair feeds": 373,
        "a conditional pair": 552,
        "a container row": 117,
        "a crossModule item": 558,
        "a crossModuleCycle item": 32,
        "a cycle matched across an overlap group": 115,
        "a cycles item": 656,
        "a edges item": 1_000,
        "a extensionHead row": 242,
        "a extensionPlacement item": 328,
        "a file-scoped owner's local placement": 88,
        "a file-scoped type": 989,
        "a free function's local pair": 45,
        "a identityShared item": 981,
        "a implicitMember row": 218,
        "a implicitMemberCase item": 22,
        "a implicitOnly item": 39,
        "a implicitOnly row": 237,
        "a inferredReceiver item": 280,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 596,
        "a key decided past its first part": 999,
        "a local method's local placement": 89,
        "a local placement under extensionPlacement": 86,
        "a local twin": 464,
        "a local type in a record no key stands on": 46,
        "a local type in a record two keys stand on": 61,
        "a local type in a record two keys stand on, in a method's nested function": 57,
        "a local type in an extension named as another local type": 54,
        "a local type in an extension of another target's type": 30,
        "a local type in an extension of the file-scoped one of two namesakes": 60,
        "a local type's record left of its namesake's": 36,
        "a localTypePlacement item": 540,
        "a member row": 580,
        "a memberCase row": 223,
        "a merge under a shared key": 487,
        "a merged edge both sides hold": 101,
        "a merged syntax edge whose first edge is in a later file": 75,
        "a merged syntax edge whose first edge is on a later line of one file": 95,
        "a merged syntax edge with mixed `aliasOnly`": 484,
        "a merged syntax edge with two positions": 316,
        "a mixedSites row": 245,
        "a modulePairs item": 952,
        "a moduleValues item": 993,
        "a nested function's local placement": 95,
        "a nested type in a group under its alias": 31,
        "a nestingFamily item": 313,
        "a noIndexValue item": 492,
        "a noSyntaxValue item": 617,
        "a one-sided member whose components differ": 64,
        "a ownerlessReferrer item": 70,
        "a package edge to a target with no Swift source": 184,
        "a plain mention abroad beside a reference at home": 34,
        "a plain mention at home and one abroad": 31,
        "a plain row": 878,
        "a pluginTarget item": 734,
        "a qualifier OR-ed with a signature site": 42,
        "a qualifier row": 259,
        "a qualifierMember row": 241,
        "a qualifierReference item": 73,
        "a record not named as its type's path right of another type's": 33,
        "a record of a type's last name left of the type's": 42,
        "a reexport item": 434,
        "a referrer merged from containers of two spellings": 117,
        "a referrer's rows of one line merged": 171,
        "a referrer's rows of two files merged": 304,
        "a referrer's unplaced row merged with a placed one": 149,
        "a referrers item": 1_000,
        "a row in both targets": 291,
        "a shared key": 999,
        "a shared-key cycle whose components differ": 219,
        "a signature row": 237,
        "a signatureExpression item": 110,
        "a stale syntax cycle": 76,
        "a system module": 950,
        "a systemModule item": 298,
        "a test-scope split": 225,
        "a testModules item": 225,
        "a testModules item with an edge between the target's own types": 135,
        "a testScope item": 225,
        "a toolchain import": 216,
        "a typealiasExpansion item": 468,
        "a unclassified item": 994,
        "an agreed edge": 426,
        "an agreed module pair": 84,
        "an agreed referrer": 413,
        "an attribute's name alone": 137,
        "an attribute's name beside a member": 57,
        "an attribute's name beside a plain mention": 37,
        "an attribute's name beside a qualifier": 58,
        "an attribute's name beside a signature": 32,
        "an attribute's name beside an extension's head": 35,
        "an attribute's name beside an implicit reference": 88,
        "an attributeName cycle": 59,
        "an attributeName edge": 239,
        "an attributeName referrer": 190,
        "an edge merged from rows of two spellings": 94,
        "an edge only its references inside an `#if` explain": 288,
        "an enclosing alias": 135,
        "an enclosing alias across modules": 24,
        "an excluded pair": 542,
        "an excluded pair to `Swift`": 190,
        "an excluded pair to `_Concurrency`": 210,
        "an excluded pair to `_StringProcessing`": 225,
        "an excluded self pair": 124,
        "an extension's initial value's local placement": 78,
        "an extension's record left of its type's": 33,
        "an implicit edge with a plain mention": 154,
        "an index cycle over two syntax cycles": 104,
        "an initial value's local placement": 82,
        "an item's key held in two spellings": 751,
        "an overlap group whose ends share no member": 115,
        "an unclassified edge partly inside an `#if`": 126,
        "an unclassified edge whose references inside an `#if` weren't counted": 304,
        "an unplaced row merged with a placed one": 183,
        "items of every family": 148,
        "one outermost name in two modules": 56,
        "rows of one line merged": 201,
        "rows of two files merged": 362,
        "rows of two masks merged": 271,
        "two items of one family, kind and side": 1_000,
        "two local types of one path on one line": 40,
        "two same-side cycles of two sizes tied on the first member": 161,
        "two same-side cycles tied on the first member and size": 128
    ]

    /// How many of the thousand draws with an index run reach each label.
    static let runCensus: [String: Int] = [
        "a container row": 97,
        "a cycles item on the index side": 326,
        "a cycles item on the syntax side": 423,
        "a edges item on the index side": 732,
        "a edges item on the syntax side": 734,
        "a modulePairs item on the index side": 581,
        "a modulePairs item on the syntax side": 544,
        "a moduleValues item on no side": 732,
        "a notCompared block": 265,
        "a referrers item on the index side": 731,
        "a referrers item on the syntax side": 734,
        "a testModules item on the syntax side": 194,
        "index run absent": 43,
        "index run failed": 42,
        "index run indexPredatesM7b": 53,
        "index run noIndexRows": 51,
        "index run predatesM7": 40,
        "index run ran": 735,
        "index run skipped": 36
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
