//
//  CrossCheckCausesTests+Pairs.swift
//  SwiftStatsCoreTests
//
//  Two causes planted in `CrossCheckWorld.sample`: on one item, for every
//  two entries that can share one, and a few whole worlds worked by hand.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckCausesTests {
    /// A site of the sample for each place two entries can share.
    private static let sharedSites: [CrossCheckSite.Place: CrossCheckSite] = [
        .pair: CrossCheckSite(from: "Core", into: "Argon", end: .into),
        .pluginPair: CrossCheckSite(from: "Gen", into: "Argon", end: .into),
        .slot: CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into),
        .owner: CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into),
        .family: CrossCheckSite(from: "Core/Outer.Left", into: "Core/Outer.Right", end: .into),
        .nested: CrossCheckSite(from: "Core/Outer", into: "Core/Outer.Left", end: .into),
        .crossModule: CrossCheckSite(from: "Ext/Desk", into: "Core/Desk", end: .into),
        .pluginSlot: CrossCheckSite(from: "Gen/Tool", into: "Gen/Kit", end: .into),
        .closing: CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
    ]
    /// How many ordered pairs of entries share an item, by hand from the
    /// roles, each two entries counted twice: 2 of imports, 51 of index
    /// edges by evidence, end, target and family, 9 of syntax edges, 4 of
    /// a plugin's, 2 of nested rows, 41 of cycles, and 36 of local types
    /// and what else they meet.
    private static let sharedPairCount = 290

    /// The earlier in §6.3's list of the two entries' kinds.
    private static func earlier(_ first: CrossCheckCause, _ second: CrossCheckCause) -> CrossCheckKind? {
        CrossCheckWorld.listOrder.first { $0 == first.kind || $0 == second.kind }
    }

    /// Whether the item at `slot` is one that `causes` share at `site`: the
    /// pair or edge there, the referrer when one type is nested in the
    /// other, or a cycle, only M7's when one cause makes a cycle across
    /// modules, whose kind is "for the item itself" (§6.3.1). An edge's own
    /// referrer is derived, and can take the referenced type's kind first.
    private static func isShared(
        _ slot: CrossCheckSlot,
        _ causes: [CrossCheckCause],
        _ site: CrossCheckSite
    ) -> Bool {
        let isCycle = causes.allSatisfy { $0.group == .cycles }
        switch slot.family {
        case .cycles:
            return isCycle && (slot.side == .index || causes.contains { $0.kind == .crossModuleCycle } == false)

        case .edges, .modulePairs:
            return isCycle == false && slot.key == site.key

        case .referrers:
            return CrossCheckWorld.isNested(site.from, site.into) && slot.key == site.key.reversed()

        default:
            return false
        }
    }

    /// For every two entries that share an item, one of the item's kinds is
    /// the earlier of theirs, none is earlier, and every difference of the
    /// world is accounted for.
    @Test("an item two entries share takes the earlier of their kinds", arguments: CrossCheckCause.Group.allCases)
    func sharedItemTakesTheEarlierKind(_ group: CrossCheckCause.Group) {
        for first in CrossCheckCauses.entries(of: group) {
            for second in CrossCheckCauses.all {
                guard let place = CrossCheckCauses.sharedPlace(first, second), let site = Self.sharedSites[place] else {
                    continue
                }
                let base = CrossCheckWorld.sample
                #expect(CrossCheckCauses.share(first, second, at: site, in: base), "\(first) and \(second)")
                let world = CrossCheckCauses.plantedTogether(first, second, at: site, in: base)
                #expect(world.unaccounted.isEmpty, "\(first) and \(second)")
                let kinds = world.items.filter { Self.isShared($0.key, [first, second], site) }.map(\.value)
                let expected = Self.earlier(first, second)
                #expect(kinds.isEmpty == false && kinds.allSatisfy { $0 == expected }, "\(first) and \(second)")
            }
        }
    }

    /// Two causes of two cycles that overlap: M7's through a member and the
    /// syntax side's through a type under an `#if`. The two are one group,
    /// so both cycles take the group's earliest kind, and each edge keeps
    /// its own.
    @Test("two cycles that overlap take one kind")
    func overlappingCyclesTakeOneKind() {
        let causes = [Self.cause("memberCycle"), Self.cause("conditionalMemberCycle")].compactMap(\.self)
        let site = CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
        let world = causes.reduce(.sample) { $1.planted(in: $0, at: site) }
        #expect(Self.lines(world) == [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma: buildConfiguration",
            "cycles syntax Core/Alpha > Core/Beta > Core/Gamma > Core/Guarded: buildConfiguration",
            "edges index Core/Gamma > Core/Alpha: inferredReceiver",
            "edges syntax Core/Gamma > Core/Guarded: buildConfiguration",
            "edges syntax Core/Guarded > Core/Alpha: buildConfiguration",
            "referrers index Core/Alpha > Core/Gamma: inferredReceiver",
            "referrers syntax Core/Alpha > Core/Guarded: buildConfiguration",
            "referrers syntax Core/Guarded > Core/Gamma: buildConfiguration"
        ])
    }

    /// One edge of M7's that widens a cycle both sides have: neither
    /// side's cycle has an equal, and the edge explains both.
    @Test("an edge that widens a cycle both sides have gives two items")
    func widenedCycleIsTwoItems() {
        var world = CrossCheckWorld.sample
        world.agree("Core/Gamma", "Core/Day")
        let site = CrossCheckSite(from: "Core/Night", into: "Core/Gamma", end: .into)
        let changed = Self.cause("attributeMention").map { $0.planted(in: world, at: site) } ?? world
        #expect(Self.lines(changed) == [
            "cycles index Core/Day > Core/Gamma > Core/Night: attributeName",
            "cycles syntax Core/Day > Core/Night: attributeName",
            "edges index Core/Night > Core/Gamma: attributeName",
            "referrers index Core/Gamma > Core/Night: attributeName"
        ])
    }

    /// A type under an `#if` naming a type that has no row for another
    /// reason: the edge has both meanings, and its referrer the referenced
    /// type's alone, which comes "then" before the edge's (§6.3.1).
    @Test("a referrer takes its referenced type's kind before its edge's")
    func referrerTakesTheReferencedTypesKindFirst() {
        let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)
        let half = Self.cause("unindexedType").map { $0.planted(in: .sample, at: site) } ?? .sample
        let world = Self.cause("conditionalType").map { $0.planted(in: half, at: site.turned) } ?? half
        #expect(Self.lines(world) == [
            "edges syntax Core/Desk > Core/Lamp: buildConfiguration",
            "referrers syntax Core/Lamp > Core/Desk: noIndexValue"
        ])
    }

    /// A conditional import, an import of a system module and a re-export, all
    /// of one importer: `ceAll` is 5 against 4, which two pairs less one
    /// explain; the value takes the earlier kind of the three.
    @Test("a module value sums the pairs that feed it")
    func valueSumsItsPairs() {
        let plants = [("conditionalImport", "Argon"), ("systemImport", "Darwin"), ("reexportedModule", "CShim")]
        let world = plants.reduce(CrossCheckWorld.sample) { world, plant in
            let site = CrossCheckSite(from: "App", into: plant.1, end: .into)
            return Self.cause(plant.0).map { $0.planted(in: world, at: site) } ?? world
        }
        #expect(Self.lines(world) == [
            "modulePairs index App > CShim: reexport",
            "modulePairs syntax App > Argon: buildConfiguration",
            "modulePairs syntax App > Darwin: systemModule",
            "moduleValues both App > ceAll: buildConfiguration"
        ])
    }

    /// A cause of an edge and one of a module pair, a value or a test target
    /// share nothing: together they give both one's items.
    @Test("a cause of an edge and one of a module give both one's items", arguments: moduleExamples)
    func causesApartGiveBothItems(_ module: Example) {
        for edge in Self.placementExamples {
            let causes = [(Self.cause(module.entry), module), (Self.cause(edge.entry), edge)]
            let world = causes.reduce(CrossCheckWorld.sample) { world, plant in
                plant.0.map { $0.planted(in: world, at: plant.1.planted) } ?? world
            }
            #expect(Self.lines(world) == (module.items + edge.items).sorted(), "with \(edge)")
        }
    }

    /// The number of ordered pairs that share an item.
    @Test("290 ordered pairs of entries share an item")
    func sharedPairsAreCounted() {
        let pairs = CrossCheckCauses.all.flatMap { first in
            CrossCheckCauses.all.filter { CrossCheckCauses.sharedPlace(first, $0) != nil }
        }
        #expect(pairs.count == Self.sharedPairCount)
    }
}
