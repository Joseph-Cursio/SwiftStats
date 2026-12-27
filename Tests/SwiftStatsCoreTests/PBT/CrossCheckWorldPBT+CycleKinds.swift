//
//  CrossCheckWorldPBT+CycleKinds.swift
//  SwiftStatsCoreTests
//
//  Cycles whose edges have two kinds, and cycles that overlap (M7b PBT round
//  2, design §6.3.1). Two causes that say how an edge's references are
//  written can't share an edge, so `+Precedence`'s walk doesn't tell which of
//  their kinds comes first. A cycle through both edges does.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// Two edges of the sample's path from `Alpha` to `Gamma` that one side
    /// lacks: the one that closes the path, and one from its first type to its
    /// last.
    struct EdgePair: Sendable, CustomStringConvertible {
        /// How the closing edge's references are written.
        let closing: CrossCheckCause
        /// How the other's are.
        let across: CrossCheckCause

        /// The sample with both.
        var world: CrossCheckWorld {
            let site = CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
            let turned = CrossCheckSite(from: site.into, into: site.from, end: .into)
            return across.planted(in: closing.planted(in: .sample, at: site), at: turned)
        }

        /// Its two causes.
        var description: String {
            "\(closing) with \(across)"
        }
    }

    /// The causes that say how an edge's references are written and explain
    /// it.
    private static let explainedEvidence = CrossCheckCauses.evidence.filter { $0.kind != .unclassified }
    /// How many they are.
    private static let evidenceCount = 13

    /// Every ordered pair of them.
    static let edgePairs = explainedEvidence.flatMap { closing in
        explainedEvidence.map { EdgePair(closing: closing, across: $0) }
    }

    /// Whether `block`, the cross-check of `pair`'s world, gives its one cycle
    /// item the earlier of the two edges' kinds in §6.3's list, and every
    /// other item as the world says. Records an issue for what isn't so.
    static func checkCycleKind(_ pair: EdgePair, _ block: CrossCheckReport) -> Bool {
        let kinds = block.items.filter { $0.family == .cycles }.map(\.kind)
        let earlier = CrossCheckWorld.earliest([pair.closing.kind, pair.across.kind])
        let isEarlier = kinds == [earlier]
        if isEarlier == false {
            let given = kinds.map(\.rawValue).joined(separator: ", ")
            Issue.record("\(pair): \(given), not \(earlier?.rawValue ?? "a kind")")
        }
        return checkItems(pair.world, block) && isEarlier
    }

    /// Invariant: for every ordered pair of planted causes that say how an
    /// edge's references are written, a cycle through the one's edge with the
    /// other's inside takes the earlier of the two kinds in the design's list,
    /// and each edge and referrer keeps its own.
    /// Why it holds: design §6.3.1: the kinds of the edge items inside `U`
    /// class the cycle, "the first in list order" of them (§6.3).
    /// Why it might not: two kinds whose rules never meet on one edge may
    /// stand the wrong way round in the list, which only a cycle shows.
    /// Oracle: model (`CrossCheckCauses`' kinds, and `CrossCheckWorld`'s copy
    /// of §6.3's list), which shares the list with the product as a text, not
    /// as code; planted defect: `laterCycleKindDetected`.
    /// Tier: Strict (stop-ship). A walk: 13 causes, so 169 pairs, one site
    /// each.
    @Test(
        "a cycle through two planted edges takes the earlier of their kinds, for every ordered pair of them",
        .timeLimit(PBTBudget.timeLimit)
    )
    func cycleTakesTheEarlierEdgeKind() {
        #expect(Self.explainedEvidence.count == Self.evidenceCount)
        for pair in Self.edgePairs {
            let isRight = Self.checkCycleKind(pair, CrossCheck.make(pair.world.facts))
            #expect(isRight, "\(pair)")
        }
    }

    /// Both sides have the path from `Alpha` to `Gamma`. M7's edge back from
    /// `Beta` gives it a cycle of two types of `Core`, `Gamma`'s extension in
    /// `Ext` another across modules, and the syntax side's alias joins all
    /// three of `Core`'s in one. The three cycles are one group, and rule 6
    /// is asked of each index cycle by itself.
    @Test("an index cycle of one module isn't crossModuleCycle for overlapping what one across modules overlaps")
    func cycleBesideOneAcrossModules() {
        let ends = CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
        let back = CrossCheckSite(from: "Core/Beta", into: "Core/Alpha", end: .into)
        let abroad = CrossCheckSite(from: "Core/Gamma", into: "Core/Gamma", end: .into)
        let plants = [
            (CrossCheckCauses.aliasCycle, ends), (CrossCheckCauses.memberCycle, back),
            (CrossCheckCauses.crossModuleCycle, abroad)
        ]
        let world = plants.reduce(CrossCheckWorld.sample) { $1.0.planted(in: $0, at: $1.1) }
        let block = CrossCheck.make(world.facts)

        #expect(Self.itemLines(block).filter { $0.hasPrefix("cycles ") } == [
            "cycles index Core/Alpha > Core/Beta: crossModule",
            "cycles index Core/Gamma > Ext/Partner: crossModuleCycle",
            "cycles syntax Core/Alpha > Core/Beta > Core/Gamma: crossModule"
        ])
        let isRight = Self.checkItems(world, block)
        #expect(isRight)
    }

    @Test("a planted defect's block fails the cycle kinds' check: the later of two edges' kinds taken")
    func laterCycleKindDetected() {
        let pairs = Self.edgePairs.filter { pair in
            pair.closing.name == "qualifierMention" && pair.across.name == "defaultArgument"
        }

        #expect(pairs.count == 1)
        for pair in pairs {
            let block = CrossCheck.make(pair.world.facts)
            let isRight = Self.checkCycleKind(pair, block)
            #expect(isRight)
            PlantedDefect.expectDetected("the later kind of a cycle", sourceLocation: #_sourceLocation) {
                Self.checkCycleKind(pair, Self.relabellingCycles(block, .qualifierReference, as: .signatureExpression))
            }
        }
    }
}
