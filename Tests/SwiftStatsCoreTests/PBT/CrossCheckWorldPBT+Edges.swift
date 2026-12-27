//
//  CrossCheckWorldPBT+Edges.swift
//  SwiftStatsCoreTests
//
//  The planted worlds' property for family group (b): type edges and
//  referrers, with its examples and its planted defect.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// Invariant: on facts of a package that both sides agree on, with none,
    /// one or two planted causes of a one-sided type edge or referrer, the
    /// items are exactly the causes', each of the kind whose printed meaning
    /// explains it: the edge on the side that has it, the referrer it implies,
    /// and any cycle it closes or widens. Two causes on one edge give the
    /// earlier kind in the list.
    /// Why it holds: design §6.3 prints one meaning for each kind, §6.2 says
    /// what is compared, and §6.3.1 how a referrer takes its edge's kind.
    /// Why it might not: a mask holds every reference behind a pair, so a rule
    /// that reads one bit misses what stands beside it; the two ends, the
    /// place of the code and the `#if`s each have a rule of their own, tried in
    /// one order; and a type may be found by the wrong record or line.
    /// Oracle: model (`CrossCheckCauses` over `CrossCheckWorld`), which shares
    /// the design's sentences and the facts' types with the product, and no
    /// code; its header names the entries that rest on a deciding rule and
    /// not on a meaning; planted defects: `foreignExtensionBeforeModulesDetected`
    /// and `CrossCheckWorldPBT+Defects`.
    /// The runs are `CrossCheckWorldGen.edgeRuns`, 1,590. The rarest required
    /// label, `plainMentionAndImplicit`, comes in 895 of 50,000 draws
    /// (`CrossCheckWorldGenTests`), so 1,590 runs miss it with a chance of
    /// about 3 × 10⁻¹³ (design D14's 10⁻⁶ asks for 765, and 1,151 with a margin
    /// of a half).
    /// Tier: Strict (stop-ship).
    @Test(
        "planted causes of type edges and referrers give exactly their items, each of the kind its meaning says",
        .timeLimit(PBTBudget.timeLimit)
    )
    func edgeItemsAreThePlantedCauses() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(CrossCheckWorldGen.edgeRuns),
            input: CrossCheckWorldGen.edgeCases
        ) { drawn in
            PBTTrace.note(drawn)
            CrossCheckWorldGen.labels(drawn.planting).forEach(tally.fire)
            let world = drawn.planting.world
            if Self.checkItems(world, CrossCheck.make(world.facts)) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents(of: .edges), unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a type named as an attribute and at every other site but a plain one is attributeName, edge and referrer")
    func attributeBesideOtherSitesIsAttributeName() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let world = CrossCheckCauses.attributeBesideOtherSites.planted(in: .sample, at: site)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "edges index Core/Desk > Core/Lamp: attributeName", "referrers index Core/Lamp > Core/Desk: attributeName"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("an edge through an alias stays typealiasExpansion though every reference behind it is in an #if")
    func conditionalAliasKeepsItsKind() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let world = CrossCheckCauses.conditionalAliasedReferences.planted(in: .sample, at: site)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "edges syntax Core/Desk > Core/Lamp: typealiasExpansion",
            "referrers syntax Core/Lamp > Core/Desk: typealiasExpansion"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a planted defect's block fails the planted worlds' check: rule 11 tried before rule 7")
    func foreignExtensionBeforeModulesDetected() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Ext/Cup", end: .into)
        let world = CrossCheckCauses.foreignExtension.planted(in: .sample, at: site)

        Self.expectDetected("rule 11 before rule 7", in: world, sourceLocation: #_sourceLocation) { block in
            CrossCheckPBT.relabelling(block, .crossModule, as: .extensionPlacement)
        }
    }
}
