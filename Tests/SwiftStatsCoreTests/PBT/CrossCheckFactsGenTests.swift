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
/// label for each way rule 13 could give it to a wrong type), and each
/// counted module value that is one more than its pairs (with no pair
/// feeding it, and beside one that would explain it but feeds another) an
/// exact number of times; every draw's shuffle holds the same members;
/// and the draws' cycles are the SCCs their edges give, but for the stale
/// one. The counts hold under this engine's generator code and the
/// reference as it stands; a change to either, or to a pool or rate in
/// `CrossCheckFactsGen`, redraws them.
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
        "a attributeExtensionHead row": 254,
        "a attributeMember row": 229,
        "a attributeName item": 322,
        "a attributeName row": 292,
        "a attributePlain row": 243,
        "a attributeQualifier row": 230,
        "a attributeSignature row": 244,
        "a bare row": 233,
        "a buildConfiguration item": 568,
        "a caDirect difference beside unrelated pair items": 241,
        "a caDirect difference no pair feeds": 389,
        "a caTests difference beside unrelated pair items": 233,
        "a caTests difference no pair feeds": 386,
        "a ceAll difference beside unrelated pair items": 141,
        "a ceAll difference no pair feeds": 192,
        "a cePackage difference beside unrelated pair items": 197,
        "a cePackage difference no pair feeds": 326,
        "a conditional pair": 519,
        "a crossModule item": 603,
        "a crossModuleCycle item": 39,
        "a cycle matched across an overlap group": 110,
        "a cycles item": 549,
        "a edges item": 1_000,
        "a extensionHead row": 258,
        "a extensionPlacement item": 307,
        "a file-scoped owner's local placement": 123,
        "a file-scoped type": 985,
        "a free function's local pair": 47,
        "a identityShared item": 865,
        "a implicitMember row": 257,
        "a implicitMemberCase item": 46,
        "a implicitOnly item": 68,
        "a implicitOnly row": 246,
        "a inferredReceiver item": 234,
        "a key decided at a non-ASCII part where NFC and code-point order disagree": 243,
        "a local method's local placement": 91,
        "a local placement under extensionPlacement": 129,
        "a local twin": 550,
        "a local type in a record no key stands on": 50,
        "a local type in a record two keys stand on": 69,
        "a local type in a record two keys stand on, in a method's nested function": 65,
        "a local type in an extension named as another local type": 59,
        "a local type in an extension of another target's type": 55,
        "a local type in an extension of the file-scoped one of two namesakes": 81,
        "a local type's record left of its namesake's": 44,
        "a localTypePlacement item": 614,
        "a member row": 509,
        "a memberCase row": 237,
        "a merged syntax edge with mixed `aliasOnly`": 220,
        "a merged syntax edge with two positions": 150,
        "a mixedSites row": 201,
        "a modulePairs item": 950,
        "a moduleValues item": 988,
        "a nested function's local placement": 121,
        "a nested type in a group under its alias": 37,
        "a nestingFamily item": 315,
        "a noIndexValue item": 491,
        "a noSyntaxValue item": 600,
        "a one-sided member whose components differ": 58,
        "a ownerlessReferrer item": 77,
        "a plain row": 797,
        "a pluginTarget item": 695,
        "a qualifier OR-ed with a signature site": 72,
        "a qualifier row": 245,
        "a qualifierMember row": 236,
        "a qualifierReference item": 98,
        "a record not named as its type's path right of another type's": 38,
        "a record of a type's last name left of the type's": 43,
        "a reexport item": 427,
        "a referrer's rows of one line merged": 147,
        "a referrer's rows of two files merged": 297,
        "a referrer's unplaced row merged with a placed one": 125,
        "a referrers item": 1_000,
        "a row in both targets": 319,
        "a shared key": 974,
        "a shared-key cycle whose components differ": 213,
        "a signature row": 235,
        "a signatureExpression item": 183,
        "a stale syntax cycle": 82,
        "a system module": 957,
        "a systemModule item": 348,
        "a testModules item": 109,
        "a testScope item": 109,
        "a toolchain import": 250,
        "a typealiasExpansion item": 434,
        "a unclassified item": 996,
        "an attribute's name alone": 149,
        "an attribute's name beside a member": 72,
        "an attribute's name beside a plain mention": 69,
        "an attribute's name beside a qualifier": 79,
        "an attribute's name beside a signature": 70,
        "an attribute's name beside an extension's head": 82,
        "an attribute's name beside an implicit reference": 117,
        "an attributeName cycle": 53,
        "an attributeName edge": 322,
        "an attributeName referrer": 263,
        "an enclosing alias": 104,
        "an enclosing alias across modules": 30,
        "an extension's initial value's local placement": 96,
        "an extension's record left of its type's": 41,
        "an implicit edge with a plain mention": 180,
        "an index cycle over two syntax cycles": 103,
        "an initial value's local placement": 120,
        "an unplaced row merged with a placed one": 152,
        "one outermost name in two modules": 56,
        "rows of one line merged": 196,
        "rows of two files merged": 342,
        "rows of two masks merged": 226,
        "two local types of one path on one line": 47,
        "two same-side cycles of two sizes tied on the first member": 138,
        "two same-side cycles tied on the first member and size": 131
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
