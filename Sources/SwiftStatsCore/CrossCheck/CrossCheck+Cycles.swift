//
//  CrossCheck+Cycles.swift
//  SwiftStatsCore
//
//  The cycles of the cross-check (M7b, design §6.2.5, §6.3.1, C1): the
//  index's from `typeIndex.cycle`, the syntax side's production cycles,
//  each by its members' keys, so two of one side with the same keys are one
//  cycle, as edges with the same keys are one edge. Two cycles on opposite
//  sides overlap when they share a member; an overlap group is a connected
//  set of them.
//  Within a group a cycle with an equal member set on the other side
//  matches; every other one is an item, listing the other side's cycles in
//  the group. An item is classed with the first of rule 6 (an index cycle
//  across modules), rules 1–5 on every member of the group's union `U`,
//  and the kinds of the edge items inside `U`, only when every member of
//  `U` without a counterpart has a member rule, no edge item inside `U` is
//  unclassified, and the cycles are reproduced: the strongly connected
//  components over the edges inside `U` on both sides plus the index-only
//  ones are the group's index cycles, and plus the syntax-only ones its
//  syntax cycles (waived when a member of `U` is shared).
//

extension CrossCheck {
    /// One cycle, by its members' keys.
    private struct Cycle: Hashable {
        /// The side holding it.
        let side: CrossCheckSide
        /// Its members.
        let members: Set<CrossCheckKey>
    }

    /// `cycles` split into overlap groups: connected sets under "on
    /// opposite sides and sharing a member".
    private static func overlapGroups(_ cycles: [Cycle]) -> [[Cycle]] {
        var parent = Array(cycles.indices)
        func root(_ start: Int) -> Int {
            var node = start
            while parent[node] != node {
                parent[node] = parent[parent[node]]
                node = parent[node]
            }
            return node
        }
        var holding: [CrossCheckKey: (index: [Int], syntax: [Int])] = [:]
        for (place, cycle) in cycles.enumerated() {
            for member in cycle.members {
                if cycle.side == .index {
                    holding[member, default: ([], [])].index.append(place)
                } else {
                    holding[member, default: ([], [])].syntax.append(place)
                }
            }
        }
        for sides in holding.values {
            for first in sides.index {
                for second in sides.syntax {
                    parent[root(first)] = root(second)
                }
            }
        }
        return Dictionary(grouping: cycles.indices) { root($0) }.values.map { $0.sorted().map { cycles[$0] } }
    }

    /// The strongly connected components of two or more of `nodes` under
    /// `edges` (those between two of `nodes`).
    private static func components(of nodes: Set<CrossCheckKey>, edges: [EdgeKey]) -> Set<Set<CrossCheckKey>> {
        let listed = Array(nodes)
        let place = Dictionary(uniqueKeysWithValues: listed.enumerated().map { ($1, $0) })
        var successors = Array(repeating: [Int](), count: listed.count)
        for edge in edges {
            if let source = place[edge.source], let target = place[edge.target] {
                successors[source].append(target)
            }
        }
        return Set(TypeCycles.components(successors).filter { $0.count > 1 }.map { Set($0.map { listed[$0] }) })
    }

    /// Compares the cycles (§6.2.5), those of one side with the same keys
    /// merged into the first.
    mutating func compareCycles() {
        var numbered: [Int: Set<CrossCheckKey>] = [:]
        for row in facts.indexTypes {
            if let cycle = row.cycle {
                numbered[cycle, default: []].insert(facts.key(of: row))
            }
        }
        var cycles = numbered.sorted { $0.key < $1.key }.map { Cycle(side: .index, members: $0.value) }
        for members in facts.syntaxCycles {
            let types = members.compactMap { syntaxTypes[$0] }
            if types.count == members.count, types.contains(where: \.isTest) == false {
                cycles.append(Cycle(side: .syntax, members: Set(types.map { facts.key(of: $0.identity) })))
            }
        }
        var merged: Set<Cycle> = []
        for group in Self.overlapGroups(cycles.filter { merged.insert($0).inserted }) {
            compareGroup(group)
        }
    }

    /// Lists the unmatched cycles of the overlap group `group`.
    private mutating func compareGroup(_ group: [Cycle]) {
        let indexSets = group.filter { $0.side == .index }.map(\.members)
        let syntaxSets = group.filter { $0.side == .syntax }.map(\.members)
        agreements[.cycles, default: 0] += Set(indexSets).intersection(Set(syntaxSets)).count
        let union = group.reduce(into: Set<CrossCheckKey>()) { $0.formUnion($1.members) }
        let inside = edgeKinds.filter { union.contains($0.key.source) && union.contains($0.key.target) }
        for cycle in group {
            let others = cycle.side == .index ? syntaxSets : indexSets
            if others.contains(cycle.members) {
                continue
            }
            let overlapping = others.map(membersInOrder)
                .sorted { CrossCheckOrder.precedes(cycleOrder($0), cycleOrder($1)) }
            let members = membersInOrder(cycle.members)
            let detail = CrossCheckItem.Cycle(
                members: members.map(endpoint),
                overlapping: overlapping.map { $0.map(endpoint) }
            )
            let kind = cycleKind(cycle, union: union, inside: inside, indexSets: indexSets, syntaxSets: syntaxSets)
            add(kind, .cycle(detail, side: cycle.side), key: cycleOrder(members), position: [])
        }
    }

    /// `members` in key order: their endpoints' parts, listed in NFC.
    private func membersInOrder(_ members: Set<CrossCheckKey>) -> [CrossCheckKey] {
        members.sorted { CrossCheckOrder.precedes(order(of: $0), order(of: $1)) }
    }

    /// The sort key of a cycle whose members are `ordered`: its first
    /// member's parts, its size, then every member's parts.
    private func cycleOrder(_ ordered: [CrossCheckKey]) -> [CrossCheckOrder] {
        let first = ordered.first.map { order(of: $0) } ?? []
        return first + [.number(ordered.count)] + ordered.flatMap { order(of: $0) }
    }

    /// The kind of the unmatched `cycle` in a group with union `union`,
    /// edge items `inside` and cycles `indexSets` and `syntaxSets`.
    private func cycleKind(
        _ cycle: Cycle,
        union: Set<CrossCheckKey>,
        inside: [EdgeKey: (side: CrossCheckSide, kind: CrossCheckKind)],
        indexSets: [Set<CrossCheckKey>],
        syntaxSets: [Set<CrossCheckKey>]
    ) -> CrossCheckKind {
        var found: [CrossCheckKind] = []
        if cycle.side == .index, Set(cycle.members.map(\.module)).count > 1 {
            found.append(.crossModuleCycle)
        }
        for member in union {
            let rules = memberKinds(member)
            let counterpart = syntaxHolders[member] != nil && indexHolders[member] != nil
            if counterpart == false, rules.isEmpty {
                return .unclassified
            }
            found += rules
        }
        let edgeItemKinds = inside.values.map(\.kind)
        if edgeItemKinds.contains(.unclassified) {
            return .unclassified
        }
        found += edgeItemKinds
        if union.contains(where: isShared) == false {
            let both = indexEdges.keys.filter { key in
                syntaxEdges[key] != nil && union.contains(key.source) && union.contains(key.target)
            }
            let indexOnly = inside.filter { $0.value.side == .index }.map(\.key)
            let syntaxOnly = inside.filter { $0.value.side == .syntax }.map(\.key)
            if Self.components(of: union, edges: both + indexOnly) != Set(indexSets)
                || Self.components(of: union, edges: both + syntaxOnly) != Set(syntaxSets) {
                return .unclassified
            }
        }
        return CrossCheckKind.first(of: found) ?? .unclassified
    }
}
