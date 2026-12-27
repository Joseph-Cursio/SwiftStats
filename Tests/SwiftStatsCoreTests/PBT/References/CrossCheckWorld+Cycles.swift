//
//  CrossCheckWorld+Cycles.swift
//  SwiftStatsCoreTests
//
//  The cycle items of a `CrossCheckWorld` (`Docs/m7b-design-v2.md` §6.2 5
//  and §6.3.1). Cycles of the two sides that share a member, directly or
//  through others, are one group. Those of a group with no equal on the
//  other side are items, and take the earliest kind found among the group's
//  members and the edge items between them, when the three conditions of
//  §6.3.1 hold.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// Cycles of the two sides that overlap.
    private struct Group {
        /// The syntax side's.
        let syntax: Set<Set<String>>
        /// M7's.
        let index: Set<Set<String>>

        /// The members of all of them.
        var members: Set<String> {
            syntax.union(index).reduce(into: []) { $0.formUnion($1) }
        }
    }

    /// Each side's cycles by label, the test targets' left out.
    var comparedCycles: Sides<Set<String>> {
        let tests = testTargets
        let syntax = syntaxCycles.filter { cycle in cycle.contains { tests.contains($0.module) } == false }
        let labels = labelsByUSR
        return Sides(
            syntax: Set(syntax.map { Set($0.map(label(of:))) }),
            index: Set(indexCycles.map { Set($0.compactMap { labels[$0] }) })
        )
    }

    /// The groups of overlapping cycles of `sides`.
    private static func groups(_ sides: Sides<Set<String>>) -> [Group] {
        var waiting = sides.syntax.union(sides.index)
        var found: [Group] = []
        while let start = waiting.popFirst() {
            var members: Set<Set<String>> = [start]
            var size = 0
            while size != members.count {
                size = members.count
                for cycle in waiting where members.contains(where: { overlap($0, cycle, sides) }) {
                    members.insert(cycle)
                }
            }
            waiting.subtract(members)
            found.append(Group(syntax: members.intersection(sides.syntax), index: members.intersection(sides.index)))
        }
        return found
    }

    /// Whether `first` and `second` are on opposite sides and share a
    /// member. A cycle both sides have is on both.
    private static func overlap(
        _ first: Set<String>,
        _ second: Set<String>,
        _ sides: Sides<Set<String>>
    ) -> Bool {
        let isAcross = (sides.syntax.contains(first) && sides.index.contains(second))
            || (sides.index.contains(first) && sides.syntax.contains(second))
        return isAcross && first.isDisjoint(with: second) == false
    }

    /// Whether each side's edges between `members`, of `arrows`, give its
    /// cycles.
    private static func isReproduced(_ group: Group, _ members: Set<String>, _ arrows: Sides<Arrow>) -> Bool {
        let isInside = { (arrow: Arrow) in members.contains(arrow.source) && members.contains(arrow.target) }
        return cycles(arrows.syntax.filter(isInside)) == group.syntax
            && cycles(arrows.index.filter(isInside)) == group.index
    }

    /// Those of `cycles` with no equal on the other side, where the sides have
    /// the edges `arrows` and the edge items are `edges`.
    func cycleItems(
        _ cycles: Sides<Set<String>>,
        _ arrows: Sides<Arrow>,
        _ edges: [CrossCheckSlot: CrossCheckKind]
    ) -> [CrossCheckSlot: CrossCheckKind] {
        var found: [CrossCheckSlot: CrossCheckKind] = [:]
        for group in Self.groups(cycles) {
            let isExplained = isExplained(group, arrows, edges: edges)
            let kinds = isExplained ? groupKinds(group, edges: edges) : []
            for cycle in group.syntax.subtracting(group.index) {
                found[CrossCheckSlot(.cycles, .syntax, cycle.sorted())] = Self.earliest(kinds) ?? .unclassified
            }
            for cycle in group.index.subtracting(group.syntax) {
                let crosses = Set(cycle.map(Self.module)).count > 1
                let own: [CrossCheckKind] = crosses && isExplained ? [.crossModuleCycle] : []
                found[CrossCheckSlot(.cycles, .index, cycle.sorted())] = Self.earliest(own + kinds) ?? .unclassified
            }
        }
        return found
    }

    /// The kinds of `group`'s members and of the edge items between them.
    private func groupKinds(_ group: Group, edges: [CrossCheckSlot: CrossCheckKind]) -> [CrossCheckKind] {
        let members = group.members
        return members.flatMap { typeKinds[$0] ?? [] } + edges.filter { members.isSuperset(of: $0.key.key) }.values
    }

    /// Whether §6.3.1's three conditions hold for `group`, where the sides
    /// have the edges `arrows`.
    private func isExplained(
        _ group: Group,
        _ arrows: Sides<Arrow>,
        edges: [CrossCheckSlot: CrossCheckKind]
    ) -> Bool {
        let members = group.members
        let alone = members.filter { usr($0) == nil || syntaxIdentity($0) == nil }
        return alone.allSatisfy { typeKinds[$0]?.isEmpty == false }
            && edges.contains { members.isSuperset(of: $0.key.key) && $0.value == .unclassified } == false
            && (isShared(members) || Self.isReproduced(group, members, arrows))
    }

    /// Whether several syntax types or USRs have the label of one of
    /// `members`.
    private func isShared(_ members: Set<String>) -> Bool {
        members.contains { member in
            syntaxTypes.count { label(of: $0.identity) == member } > 1
                || indexNodes.count { $0.label == member } > 1
        }
    }
}
