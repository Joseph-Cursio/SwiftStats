//
//  CrossCheckWorldPBT+Cycles.swift
//  SwiftStatsCoreTests
//
//  The planted worlds' property for family group (c): cycles, with its
//  examples and its planted defects.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// The closing place of the sample's path from `Alpha` to `Gamma`.
    private static let closing = CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)

    /// `block` with its cycles of kind `kind` given `planted`.
    private static func relabellingCycles(
        _ block: CrossCheckReport,
        _ kind: CrossCheckKind,
        as planted: CrossCheckKind
    ) -> CrossCheckReport {
        CrossCheckPBT.replacing(block, items: block.items.map { item in
            item.family == .cycles && item.kind == kind ? CrossCheckItem(kind: planted, detail: item.detail) : item
        })
    }

    /// Invariant: on facts of a package that both sides agree on, with none,
    /// one or two planted causes that close a path into a cycle on one side,
    /// the items are exactly the causes': the cycle, any cycle of the other
    /// side that it widens, and the edges and referrers that close it. The
    /// cycle takes the earliest kind among its overlap group's members and
    /// edge items, and is `unclassified` when one of those is, or when the
    /// edges don't give the stored cycles.
    /// Why it holds: design §6.3.1 derives a cycle's kind from its group, and
    /// §6.3 prints the meanings of the kinds it takes.
    /// Why it might not: a cycle that isn't reproduced by its edges must
    /// explain nothing, unless a shared key says why; one unclassified edge
    /// inside must stop the rest from explaining it; and a cycle across
    /// modules has a kind of its own that the syntax side's doesn't take.
    /// Oracle: model (`CrossCheckCauses` over `CrossCheckWorld`, whose cycles
    /// come from what each type reaches, not from Tarjan's algorithm), which
    /// shares the design's sentences and the facts' types with the product,
    /// and no code; planted defects: `unclassifiedEdgeIgnoredDetected`,
    /// `sharedKeyNotWaivedDetected` and `CrossCheckWorldPBT+Defects`.
    /// The runs are `CrossCheckWorldGen.cycleRuns`, 440. The rarest required
    /// label, `strayCycleBesideUnmeasured`, comes in 2,383 of 50,000 draws
    /// (`CrossCheckWorldGenTests`), so 440 runs miss it with a chance of about
    /// 5 × 10⁻¹⁰ (design D14's 10⁻⁶ asks for 283, and 428 with a margin of a
    /// half).
    /// Tier: Strict (stop-ship).
    @Test(
        "planted causes of cycles give exactly their items, each of the kind its overlap group explains",
        .timeLimit(PBTBudget.timeLimit)
    )
    func cycleItemsAreThePlantedCauses() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(
            count: PBTBudget.runs(CrossCheckWorldGen.cycleRuns),
            input: CrossCheckWorldGen.cycleCases
        ) { drawn in
            PBTTrace.note(drawn)
            CrossCheckWorldGen.labels(drawn.planting).forEach(tally.fire)
            let world = drawn.planting.world
            if Self.checkItems(world, CrossCheck.make(world.facts)) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents(of: .cycles), unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a cycle that only M7 has, since two syntax types share a member's key, is identityShared, with no edge item")
    func sharedKeyCycleExplained() {
        let world = CrossCheckCauses.sharedSyntaxKeyCycle.planted(in: .sample, at: Self.closing)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma > Core/Shared: identityShared"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a stored syntax cycle that no edges give leaves its overlap group unclassified, not the edge")
    func strayStoredCycleUnclassified() {
        let world = CrossCheckCauses.strayStoredCycle.planted(in: .sample, at: Self.closing)
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block) == [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma: unclassified",
            "cycles syntax Core/Alpha > Core/Gamma: unclassified",
            "edges index Core/Gamma > Core/Alpha: inferredReceiver",
            "referrers index Core/Alpha > Core/Gamma: inferredReceiver"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a planted defect's block fails the planted worlds' check: a cycle explained beside an unclassified edge")
    func unclassifiedEdgeIgnoredDetected() {
        let world = CrossCheckCauses.plainMentionInCycle.planted(in: .sample, at: Self.closing)

        Self.expectDetected("an unclassified edge ignored", in: world, sourceLocation: #_sourceLocation) { block in
            Self.relabellingCycles(block, .unclassified, as: .inferredReceiver)
        }
    }

    @Test("a planted defect's block fails the planted worlds' check: a shared key's cycle held to its edges")
    func sharedKeyNotWaivedDetected() {
        let world = CrossCheckCauses.sharedSyntaxKeyCycle.planted(in: .sample, at: Self.closing)

        Self.expectDetected("a shared key not waived", in: world, sourceLocation: #_sourceLocation) { block in
            Self.relabellingCycles(block, .identityShared, as: .unclassified)
        }
    }
}
