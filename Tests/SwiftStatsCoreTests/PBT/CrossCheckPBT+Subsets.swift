//
//  CrossCheckPBT+Subsets.swift
//  SwiftStatsCoreTests
//
//  `fixtureSubsetsStayClassified` (M7b, design §9.4, T11): the Coupling
//  fixture's T1 facts with a random set of M7 identities dropped on both
//  sides (syntax types by key with their edges, index rows by key with
//  the `typeEdge` rows naming them), cycles recomputed here by
//  `ReachabilityModel` (the syntax side's over the kept stored edges, the
//  index side's over the kept `edge` rows with a referrer, numbered by size
//  and then first member), classify every
//  item into a kind of §9.1's table, unclassified only for the two items
//  rule 13 (`localTypePlacement`, step 11) classes, `Locals → Ledger` and
//  its referrer, and only once the local `Collector`s that explain them
//  are dropped while their ends stay, or for the `Collector`s' own once
//  `Locals` is dropped; a meta-test checks the dropping keeps the two
//  sides' keys aligned, and that dropping nothing reproduces the stored
//  cycles; planted defects feed misaligned subsets to the checks.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// The base runs of `fixtureSubsetsStayClassified`, over the engine's
    /// 100: the fixture is scanned once per test (a few seconds), each run
    /// is one cross-check over its facts (a millisecond or two). Its
    /// rarest required class drops the two local `Collector`s, which go
    /// together, and keeps `Locals` and `Ledger`: each key is dropped when
    /// its own draw is under the share (a tenth, three tenths or six
    /// tenths, equally likely), so it comes with chance `(0.19 · 0.9² +
    /// 0.51 · 0.7² + 0.84 · 0.4²) / 3 = 0.179`, and 130 runs miss it with
    /// chance `0.821^130`, about 7 × 10⁻¹² (design D14 asks for 10⁻⁶). The
    /// placement kept whole comes with chance `(0.9⁴ + 0.7⁴ + 0.4⁴) / 3`,
    /// about 0.31, and a broken stored cycle fired in 93 of step 9's 100 runs.
    static let subsetRuns = 130
    /// What the tally counts when a drop breaks a stored cycle: a member
    /// dropped, another kept.
    static let brokenCycle = "a stored cycle broken"
    /// What it counts when `Locals`, `Ledger` and the local `Collector`s
    /// are all kept, so rule 13 classes `Locals → Ledger`.
    static let placementKept = "the local placement kept"
    /// What it counts when the `Collector`s are dropped and `Locals` and
    /// `Ledger` kept, so nothing explains `Locals → Ledger`.
    static let localsDropped = "the local types dropped, the placement's ends kept"

    /// The Coupling fixture's T1 report, from a fresh indexed scan.
    static func fixtureReport() async throws -> ScanReport {
        var scanned: ScanReport?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            scanned = outcome.report
        }
        return try #require(scanned)
    }

    /// Its facts.
    static func fixtureFacts() async throws -> CrossCheckFacts {
        CrossCheckFacts(report: try await fixtureReport())
    }

    /// Every M7 identity of `facts`, on either side.
    static func keys(_ facts: CrossCheckFacts) -> Set<CrossCheckKey> {
        Set(facts.syntaxTypes.map { facts.key(of: $0.identity) }).union(facts.indexTypes.map { facts.key(of: $0) })
    }

    /// The components of two or more of `edges` among `nodes`, as key
    /// sets.
    static func components(
        nodes: Set<CrossCheckKey>,
        edges: [(CrossCheckKey, CrossCheckKey)]
    ) -> Set<Set<CrossCheckKey>> {
        Set(ReachabilityModel.components(nodes: Array(nodes), edges: edges.filter { $0.0 != $0.1 }))
    }

    /// The index side's `edge` rows with a referrer, by key.
    static func indexEdges(_ facts: CrossCheckFacts) -> [(CrossCheckKey, CrossCheckKey)] {
        facts.typeEdges.compactMap { row in
            row.mask.contains(.edge) ? row.source.map { ($0, row.target) } : nil
        }
    }

    /// The stored cycles of each side, as key sets.
    static func storedCycles(
        _ facts: CrossCheckFacts
    ) -> (syntax: Set<Set<CrossCheckKey>>, index: Set<Set<CrossCheckKey>>) {
        let numbered = Dictionary(grouping: facts.indexTypes.filter { $0.cycle != nil }) { $0.cycle ?? 0 }
        return (
            Set(facts.syntaxCycles.map { Set($0.map { facts.key(of: $0) }) }),
            Set(numbered.values.map { Set($0.map { facts.key(of: $0) }) })
        )
    }

    /// Each member's number of `cycles`, from 1, largest first, then by
    /// first member, members and keys in code point order of their parts
    /// (design §2.4, as `TypeEdgeMaskPBT.cycleNumbers`), so equal sizes
    /// don't number in a set's order.
    static func cycleNumbers(_ cycles: Set<Set<CrossCheckKey>>) -> [CrossCheckKey: Int] {
        let ordered = cycles.map { $0.sorted(by: FixtureSubset.precedes) }
            .sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count > rhs.count : FixtureSubset.precedes(lhs[0], rhs[0])
            }
        var numbers: [CrossCheckKey: Int] = [:]
        for (place, cycle) in ordered.enumerated() {
            for member in cycle {
                numbers[member] = place + 1
            }
        }
        return numbers
    }

    /// `facts` with every identity in `dropped` gone on both sides, with
    /// the edges naming one, and both sides' cycles recomputed.
    static func subset(_ facts: CrossCheckFacts, dropping dropped: Set<CrossCheckKey>) -> CrossCheckFacts {
        subset(facts, dropping: dropped, syntaxSide: true, indexSide: true)
    }

    /// `facts` with every identity in `dropped` gone, on the sides given,
    /// with the edges naming one, and both sides' cycles recomputed.
    static func subset(
        _ facts: CrossCheckFacts,
        dropping dropped: Set<CrossCheckKey>,
        syntaxSide: Bool,
        indexSide: Bool
    ) -> CrossCheckFacts {
        var kept = facts
        let syntaxDropped = syntaxSide ? dropped : []
        let indexDropped = indexSide ? dropped : []
        kept.syntaxTypes = facts.syntaxTypes.filter { syntaxDropped.contains(facts.key(of: $0.identity)) == false }
        kept.syntaxEdges = facts.syntaxEdges.filter { edge in
            syntaxDropped.contains(facts.key(of: edge.source)) == false
                && syntaxDropped.contains(facts.key(of: edge.target)) == false
        }
        let identities = Dictionary(
            kept.syntaxTypes.map { (facts.key(of: $0.identity), $0.identity) }
        ) { first, _ in first }
        let syntaxCycles = components(
            nodes: Set(identities.keys),
            edges: kept.syntaxEdges.map { (facts.key(of: $0.source), facts.key(of: $0.target)) }
        )
        kept.syntaxCycles = syntaxCycles.map { cycle in
            cycle.compactMap { identities[$0] }.sorted(by: SyntaxCouplingPBT.identityPrecedes)
        }
        kept.typeEdges = facts.typeEdges.filter { row in
            indexDropped.contains(row.target) == false && (row.source.map(indexDropped.contains) ?? false) == false
        }
        let rows = facts.indexTypes.filter { indexDropped.contains(facts.key(of: $0)) == false }
        let numbers = cycleNumbers(components(nodes: Set(rows.map { facts.key(of: $0) }), edges: indexEdges(kept)))
        kept.indexTypes = rows.map { row in
            IndexTypeRow(
                module: row.module,
                typePath: row.typePath,
                typeFile: row.typeFile,
                usr: row.usr,
                referrersSameModule: row.referrersSameModule,
                referrersOtherModules: row.referrersOtherModules,
                referrersTests: row.referrersTests,
                cycle: numbers[facts.key(of: row)]
            )
        }
        return kept
    }

    /// The keys of the local types whose syntax edges explain
    /// `Locals → Ledger` (rule 13): the two `Collector`s'.
    static func localKeys(_ facts: CrossCheckFacts) -> Set<CrossCheckKey> {
        let placed = CrossCheckTests.localPlacements[0].key
        let width = placed.count / SyntaxCouplingPBT.pairSize
        let owner = Array(placed.prefix(width))
        let target = Array(placed.suffix(width))
        return Set(facts.syntaxEdges.filter { edge in
            guard let function = facts.functionTypes[edge.source.localTo] else {
                return false
            }
            let ownerParts = [function.module, function.typePath ?? "", function.typeFile ?? "", "nominal"]
            return ownerParts == owner && FixtureSubset.parts(facts.key(of: edge.target)) == target
        }
        .map { facts.key(of: $0.source) })
    }

    /// Whether every item of `block` has a kind of §9.1's table (as
    /// `CrossCheckReference.Kind.fixtureTable` reads it, kinds alone: the
    /// table's places are those each kind must reach, not all it may), `block`
    /// being of `facts` less `dropped`. With the local types rule 13 reads
    /// all dropped, or their owner, no item may be `localTypePlacement`, and
    /// those it classed on the other side may be unclassified: `Locals →
    /// Ledger` and its referrer, or the `Collector`s'; otherwise none may.
    /// Records an issue listing the items that don't.
    static func checkClassified(
        _ block: CrossCheckReport,
        of facts: CrossCheckFacts,
        dropping dropped: Set<CrossCheckKey>
    ) -> Bool {
        let placed = CrossCheckTests.localPlacements[0].key
        let owner = Array(placed.prefix(placed.count / SyntaxCouplingPBT.pairSize))
        let lostLocals = localKeys(facts).isSubset(of: dropped)
        let lostOwner = dropped.contains { FixtureSubset.parts($0) == owner }
        let table = CrossCheckReference.Kind.fixtureTable
            .subtracting(lostLocals || lostOwner ? [.localTypePlacement] : [])
        let kinds = Set(table.map(\.rawValue))
        let sides = (lostLocals ? ["index"] : []) + (lostOwner ? ["syntax"] : [])
        let unexplained = Set(CrossCheckTests.localPlacements.filter { sides.contains($0.side ?? "") }.map { listing in
            CrossCheckListing(family: listing.family, side: listing.side, kind: "unclassified", key: listing.key)
        })
        let stray = block.items.filter { item in
            item.kind == .unclassified
                ? unexplained.contains(CrossCheckListing(item)) == false
                : kinds.contains(item.kind.rawValue) == false
        }
        return FunctionIdentityPBT.holds(
            [
                (
                    stray.isEmpty,
                    "classes items outside §9.1's table: "
                        + stray.map { CrossCheckListing($0).description }.joined(separator: "; ")
                )
            ],
            subject: "the cross-check of a fixture subset"
        )
    }

    /// Whether `kept`, `facts` less `dropped`, keeps the two sides'
    /// keys aligned: each side's keys are its own less `dropped`, and no
    /// edge names a dropped key. Records an issue per law that fails.
    static func checkAligned(_ facts: CrossCheckFacts, kept: CrossCheckFacts, dropped: Set<CrossCheckKey>) -> Bool {
        let ownSyntax = Set(facts.syntaxTypes.map { facts.key(of: $0.identity) })
        let ownIndex = Set(facts.indexTypes.map { facts.key(of: $0) })
        let syntaxKeys = Set(kept.syntaxTypes.map { facts.key(of: $0.identity) })
        let indexKeys = Set(kept.indexTypes.map { facts.key(of: $0) })
        let syntaxNamed = kept.syntaxEdges.flatMap { [facts.key(of: $0.source), facts.key(of: $0.target)] }
        let indexNamed = kept.typeEdges.flatMap { [$0.target] + ($0.source.map { [$0] } ?? []) }
        return FunctionIdentityPBT.holds(
            [
                (syntaxKeys == ownSyntax.subtracting(dropped), "keeps syntax keys apart from the drop"),
                (indexKeys == ownIndex.subtracting(dropped), "keeps index keys apart from the drop"),
                (dropped.isDisjoint(with: syntaxNamed), "keeps a syntax edge naming a dropped key"),
                (dropped.isDisjoint(with: indexNamed), "keeps a typeEdge row naming a dropped key")
            ],
            subject: "dropping fixture keys"
        )
    }

    /// The classes `kept`, `facts` less `dropped`, falls in.
    static func subsetLabels(_ facts: CrossCheckFacts, dropped: Set<CrossCheckKey>) -> [String] {
        let stored = storedCycles(facts)
        let broken = stored.syntax.union(stored.index).contains { cycle in
            cycle.isDisjoint(with: dropped) == false && cycle.isSubset(of: dropped) == false
        }
        let placed = CrossCheckTests.localPlacements[0].key
        let width = placed.count / SyntaxCouplingPBT.pairSize
        let ends = [Array(placed.prefix(width)), Array(placed.suffix(width))]
        let endsKept = dropped.contains { ends.contains(FixtureSubset.parts($0)) } == false
        let locals = dropped.isDisjoint(with: localKeys(facts)) == false
        return (broken ? [brokenCycle] : []) + (endsKept && locals == false ? [placementKept] : [])
            + (endsKept && locals ? [localsDropped] : [])
    }

    /// Invariant: dropping a random set of M7 identities on both sides of
    /// the Coupling fixture's T1 facts, cycles recomputed, leaves every
    /// item's kind in §9.1's table and no item unclassified, except that
    /// once the local `Collector`s, which go together, are dropped `Locals →
    /// Ledger` and its referrer may be, once `Locals` is the `Collector`s'
    /// own edges and referrers may be, and no item is `localTypePlacement`.
    /// Why it holds: §6.3's rules are local to an item's endpoints and
    /// their places; dropping an identity on both sides drops its items
    /// with it, and what stays keeps the facts its rule read. Rule 13 is
    /// the one rule that reads a third identity, the local type whose
    /// syntax edge explains an index edge of its function's type; M7
    /// credits that edge to `Locals` whether the local types stay or not,
    /// so dropping them alone leaves it unexplained.
    /// Why it might not: a cycle broken by a drop is compared anew; a rule
    /// that read a dropped identity's facts (a nesting family's parent, a
    /// shared key's twin, a local type's edge) could leave an item
    /// unclassified, or keep a kind whose facts are gone.
    /// Oracle: postconditions; planted defects: one side dropped alone
    /// (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "dropping random M7 identities on both sides of the fixture's facts keeps every item in §9.1's table",
        .timeLimit(PBTBudget.timeLimit)
    )
    func fixtureSubsetsStayClassified() async throws {
        let facts = try await Self.fixtureFacts()
        let keys = Self.keys(facts)
        let locals = Self.localKeys(facts)
        #expect(locals.count == 2)
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.subsetRuns), input: FixtureSubset.drawn) { drawn in
            PBTTrace.note(drawn)
            let some = drawn.dropped(from: keys)
            let dropped = some.isDisjoint(with: locals) ? some : some.union(locals)
            Self.subsetLabels(facts, dropped: dropped).forEach(tally.fire)
            let block = CrossCheck.make(Self.subset(facts, dropping: dropped))
            if Self.checkClassified(block, of: facts, dropping: dropped) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.brokenCycle, Self.placementKept, Self.localsDropped],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("dropping keys keeps the sides aligned, dropping none reproduces the stored cycles, and one side alone fails")
    func subsetsStayAligned() async throws {
        let facts = try await Self.fixtureFacts()
        let keys = Self.keys(facts)
        let sample = FixtureSubset(share: 30, draws: (0..<FixtureSubset.drawCount).map { ($0 * 37) % 100 })
        let dropped = sample.dropped(from: keys)
        let whole = Self.subset(facts, dropping: [])

        #expect(Self.storedCycles(whole) == Self.storedCycles(facts))
        #expect(Self.checkClassified(CrossCheck.make(whole), of: facts, dropping: []))
        #expect(Self.checkAligned(facts, kept: Self.subset(facts, dropping: dropped), dropped: dropped))
        let syntaxOnly = Self.subset(facts, dropping: dropped, syntaxSide: true, indexSide: false)

        #expect(dropped.isEmpty == false && dropped.count < keys.count)
        PlantedDefect.expectDetected("the index side kept", sourceLocation: #_sourceLocation) {
            Self.checkAligned(facts, kept: syntaxOnly, dropped: dropped)
        }
        PlantedDefect.expectDetected("the syntax side dropped alone", sourceLocation: #_sourceLocation) {
            Self.checkClassified(CrossCheck.make(syntaxOnly), of: facts, dropping: dropped)
        }
    }
}
