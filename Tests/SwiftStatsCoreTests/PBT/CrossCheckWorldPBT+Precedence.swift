//
//  CrossCheckWorldPBT+Precedence.swift
//  SwiftStatsCoreTests
//
//  Walks over the whole catalogue of planted causes in
//  `CrossCheckWorld.sample`: every entry by itself, against the items worked
//  out by hand for it, and every ordered pair of entries that can share an
//  item. The properties draw both, but a given pair comes up in few of their
//  runs. The number of entries and pairs walked is written out, so a walk that
//  lost some fails.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// Two entries on one item of the sample.
    struct SharedItem: Sendable {
        /// The one planted first.
        let first: CrossCheckCause
        /// The other.
        let second: CrossCheckCause
        /// Where they are planted.
        let site: CrossCheckSite

        /// The sample with both.
        var world: CrossCheckWorld {
            CrossCheckCauses.plantedTogether(first, second, at: site, in: .sample)
        }
    }

    /// How many entries the catalogue has.
    private static let entryCount = 111
    /// How many ordered pairs of them share an item: twice 2 of imports, 66 of
    /// edges and 41 of cycles, 36 of a local type's entry first and 36 of one
    /// second.
    private static let pairCount = 290

    /// Every ordered pair of entries that share an item, the first of `group`.
    static func sharedItems(_ group: CrossCheckCause.Group) -> [SharedItem] {
        CrossCheckCauses.entries(of: group).flatMap { first in
            CrossCheckCauses.all.compactMap { second in
                CrossCheckCauses.sharedPlace(first, second)
                    .flatMap { CrossCheckCausesTests.sharedSites[$0] }
                    .map { SharedItem(first: first, second: second, site: $0) }
            }
        }
    }

    /// Whether `block`, the cross-check of `pair`'s world, gives the item the
    /// two share the earlier of their kinds in §6.3's list, and every other
    /// item as the world says. Records an issue for what isn't so.
    static func checkPrecedence(_ pair: SharedItem, _ block: CrossCheckReport) -> Bool {
        let causes = [pair.first, pair.second]
        let shared = block.items.filter { CrossCheckCausesTests.isShared(CrossCheckSlot(of: $0), causes, pair.site) }
        let earlier = CrossCheckCausesTests.earlier(pair.first, pair.second)
        let isEarlier = shared.isEmpty == false && shared.allSatisfy { $0.kind == earlier }
        if isEarlier == false {
            let kinds = shared.map(\.kind.rawValue).joined(separator: ", ")
            Issue.record("\(pair.first) with \(pair.second): \(kinds), not \(earlier?.rawValue ?? "a kind")")
        }
        return checkItems(pair.world, block) && isEarlier
    }

    /// Invariant: for every ordered pair of planted causes that can share an
    /// item, that item's kind is the earlier of the two causes' kinds in the
    /// design's list, whichever is planted first, and every other item has its
    /// own.
    /// Why it holds: design §6.3: "An item's kind is the first kind in this
    /// order whose rule applies to it".
    /// Why it might not: two rules may be tried in another order, or one that
    /// reads a whole mask may stop applying beside the other's evidence.
    /// The list's order is tested by the pairs whose two rules both apply. For
    /// two causes that both say how M7's references are written, one rule stops
    /// applying, so those pairs test the rules' reading of a mask instead: the
    /// order of two such kinds is `cycleTakesTheEarlierEdgeKind`'s. A plugin's
    /// import takes its kind by an order of its own.
    /// Oracle: model (`CrossCheckCauses`' kinds, and `CrossCheckWorld`'s copy
    /// of §6.3's list), which shares the list with the product as a text, not
    /// as code; planted defects: `laterKindDetected`,
    /// `itemBesideTheSharedOneDetected` and `pairSharingNothingDetected`.
    /// Tier: Strict (stop-ship). A walk: 290 pairs, one site each.
    @Test(
        "an item two planted causes share takes the earlier kind, for every ordered pair of them",
        .timeLimit(PBTBudget.timeLimit),
        arguments: CrossCheckCause.Group.allCases
    )
    func twoCausesTakeTheEarlierKind(_ group: CrossCheckCause.Group) {
        let pairs = Self.sharedItems(group)

        #expect(CrossCheckCause.Group.allCases.map { Self.sharedItems($0).count }.reduce(0, +) == Self.pairCount)
        #expect(pairs.isEmpty == false)
        for pair in pairs {
            let isRight = Self.checkPrecedence(pair, CrossCheck.make(pair.world.facts))
            #expect(isRight, "\(pair.first) with \(pair.second)")
        }
    }

    /// Invariant: every planted cause by itself gives the items worked out by
    /// hand for it, and no other.
    /// Why it holds: design §6.3's meaning of its kind, quoted at the entry.
    /// Why it might not: any rule that reads the entry's facts otherwise.
    /// Oracle: model (`CrossCheckCauses`), and the lines written out in
    /// `CrossCheckCausesTests`, which share the design's sentences with the
    /// product and no code; planted defects: `CrossCheckWorldPBT+Defects`.
    /// Tier: Strict (stop-ship). A walk: each of the 111 entries, at a site or
    /// two.
    @Test(
        "every planted cause by itself gives the items worked out by hand",
        .timeLimit(PBTBudget.timeLimit),
        arguments: CrossCheckCause.Group.allCases
    )
    func eachCauseGivesItsItems(_ group: CrossCheckCause.Group) {
        var walked: Set<String> = []
        for example in CrossCheckCausesTests.examples {
            guard let cause = CrossCheckCausesTests.cause(example.entry), cause.group == group else {
                continue
            }
            let world = cause.planted(in: .sample, at: example.planted)
            let block = CrossCheck.make(world.facts)
            walked.insert(cause.name)

            #expect(Self.itemLines(block) == example.items.sorted(), "\(example)")
            let isRight = Self.checkItems(world, block)
            #expect(isRight, "\(example)")
        }

        #expect(CrossCheckCauses.all.count == Self.entryCount)
        #expect(walked.isEmpty == false)
        #expect(walked == Set(CrossCheckCauses.entries(of: group).map(\.name)))
    }

    /// The edge the two share stays right; the referrer it implies is lost.
    @Test("a planted defect's block fails the precedence check: an item beside the shared one left out")
    func itemBesideTheSharedOneDetected() {
        let pairs = Self.sharedItems(.edges).filter { pair in
            pair.first.name == "unmeasuredType" && pair.second.name == "inferredMember"
        }

        #expect(pairs.count == 1)
        for pair in pairs {
            let block = CrossCheck.make(pair.world.facts)
            let isRight = Self.checkPrecedence(pair, block)
            #expect(isRight)
            PlantedDefect.expectDetected("a shared edge's referrer left out", sourceLocation: #_sourceLocation) {
                Self.checkPrecedence(
                    pair, CrossCheckPBT.replacing(block, items: block.items.filter { $0.family != .referrers })
                )
            }
        }
    }

    /// A test target's item is one no two causes share, so the block is right
    /// and shows nothing of the list's order.
    @Test("two causes that share no item fail the precedence check, though the block is the world's")
    func pairSharingNothingDetected() {
        let pair = SharedItem(
            first: CrossCheckCauses.testTargetEdges,
            second: CrossCheckCauses.testTargetEdges,
            site: CrossCheckSite(from: "CoreTests", into: "unused", end: .into)
        )
        let block = CrossCheck.make(pair.world.facts)

        let isRight = Self.checkItems(pair.world, block)
        #expect(isRight)
        PlantedDefect.expectDetected("a pair that shares nothing", sourceLocation: #_sourceLocation) {
            Self.checkPrecedence(pair, block)
        }
    }

    @Test("a planted defect's block fails the precedence check: the later of two kinds taken")
    func laterKindDetected() {
        let pairs = CrossCheckCause.Group.allCases.flatMap(Self.sharedItems).filter { pair in
            pair.first.name == "unmeasuredType" && pair.second.name == "crossModuleUse"
        }

        #expect(pairs.count == 1)
        for pair in pairs {
            let block = CrossCheck.make(pair.world.facts)
            let isRight = Self.checkPrecedence(pair, block)
            #expect(isRight)
            PlantedDefect.expectDetected("the last kind that applies", sourceLocation: #_sourceLocation) {
                Self.checkPrecedence(
                    pair,
                    CrossCheckPBT.relabelling(block, .noSyntaxValue, as: .crossModule)
                )
            }
        }
    }
}
