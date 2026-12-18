//
//  CrossCheckReferenceRun+Cycles.swift
//  SwiftStatsCoreTests
//
//  Design §6.2.5 and §6.3.1: cycles, by member keys. Index cycles come from
//  `typeIndex.cycle`. Syntax cycles are the stored ones, without those of
//  test targets (reading 80). Facts under one key are merged (§6.2), so
//  cycles of one side with one member set are one. Cycles on opposite sides
//  overlap when they share a member, and an overlap group is a connected
//  set of them. In a group, a cycle whose member set the other side also
//  has matches. Every other cycle is an item. Its candidates are rule 6,
//  rules 1–5 on each member of the group's union U, and the kinds of the
//  edge items inside U. It takes the first of them only when every member
//  of U without a counterpart has a member rule, no edge item inside U is
//  unclassified, and, unless a member of U is shared, the components of
//  size 2 or more over the edges inside U give back the group's cycles on
//  each side. The components here come from plain reachability, not the
//  checker's Tarjan, so the two don't share a mistake.
//

/// Cycles.
extension CrossCheckReferenceRun {
    /// A cycle on one side.
    struct Cycle: Hashable {
        /// Its side.
        let side: CrossCheckReference.Side
        /// Its members' keys.
        let members: Set<Key>
    }

    /// The nodes reachable from `start` along `next`, `start` included.
    static func reachable(from start: Key, next: [Key: Set<Key>]) -> Set<Key> {
        var seen: Set<Key> = [start]
        var stack = [start]
        while let node = stack.popLast() {
            for target in next[node] ?? [] where seen.insert(target).inserted {
                stack.append(target)
            }
        }
        return seen
    }

    /// The strongly connected sets of 2 or more of `nodes` over `edges`.
    static func components(of nodes: Set<Key>, edges: [EdgeKey]) -> Set<Set<Key>> {
        var next: [Key: Set<Key>] = [:]
        for edge in edges where nodes.contains(edge.source) && nodes.contains(edge.target) {
            next[edge.source, default: []].insert(edge.target)
        }
        let reach = Dictionary(uniqueKeysWithValues: nodes.map { ($0, reachable(from: $0, next: next)) })
        var found: Set<Set<Key>> = []
        for node in nodes {
            let component = nodes.filter { other in
                reach[node]?.contains(other) == true && reach[other]?.contains(node) == true
            }
            if component.count > 1 {
                found.insert(component)
            }
        }
        return found
    }

    /// The cycle items.
    func cycleItems(edges: EdgeSets) -> [Item] {
        var numbered: [Int: Set<Key>] = [:]
        for row in facts.indexTypes {
            if let number = row.cycle {
                numbered[number, default: []].insert(row.key)
            }
        }
        var cycles = numbered.values.map { Cycle(side: .index, members: $0) }
        for members in facts.syntaxCycles {
            let found = members.compactMap { types[$0] }
            if found.count == members.count, !found.contains(where: \.isTest) {
                cycles.append(Cycle(side: .syntax, members: Set(members.map(\.key))))
            }
        }
        return overlapGroups(of: Array(Set(cycles))).flatMap { groupItems($0, edges: edges) }
    }

    /// The overlap groups of `cycles`.
    func overlapGroups(of cycles: [Cycle]) -> [[Cycle]] {
        var unseen = Set(cycles.indices)
        var groups: [[Cycle]] = []
        while let start = unseen.min() {
            unseen.remove(start)
            var group = [start]
            var queue = [start]
            while let current = queue.popLast() {
                let overlapping = unseen.filter { other in
                    cycles[other].side != cycles[current].side
                        && !cycles[other].members.isDisjoint(with: cycles[current].members)
                }
                unseen.subtract(overlapping)
                group += overlapping
                queue += overlapping
            }
            groups.append(group.map { cycles[$0] })
        }
        return groups
    }

    /// The items of one overlap group.
    func groupItems(_ group: [Cycle], edges: EdgeSets) -> [Item] {
        let union = group.reduce(into: Set<Key>()) { members, cycle in members.formUnion(cycle.members) }
        let inside = edges.items.filter { union.contains($0.key.source) && union.contains($0.key.target) }
        return group.compactMap { cycle in
            guard !group.contains(where: { $0.side != cycle.side && $0.members == cycle.members }) else {
                return nil
            }
            let kind = cycleKind(cycle, group: group, union: union, inside: inside, edges: edges)
            let ordered = cycle.members.map(\.parts).sorted { first, second in
                first.lexicographicallyPrecedes(second) { lhs, rhs in
                    lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
                }
            }
            return item(.cycles, cycle.side, kind, Array(ordered.joined()))
        }
    }

    /// A cycle item's kind (design §6.3.1).
    func cycleKind(_ cycle: Cycle, group: [Cycle], union: Set<Key>, inside: [EdgeKey: Item], edges: EdgeSets) -> Kind {
        var kinds: [Kind] = []
        if cycle.side == .index, Set(cycle.members.map(\.module)).count > 1 {
            kinds.append(.crossModuleCycle)
        }
        for key in union {
            let rules = memberRules(key)
            if rules.isEmpty, syntaxHolders[key] == nil || indexHolders[key] == nil {
                return .unclassified
            }
            kinds += rules
        }
        let insideKinds = inside.values.map(\.kind)
        guard !insideKinds.contains(.unclassified) else {
            return .unclassified
        }
        guard union.contains(where: isShared) || reproduces(group, union: union, inside: inside, edges: edges) else {
            return .unclassified
        }
        return Kind.first(of: kinds + insideKinds)
    }

    /// Whether the edges inside `union` give back `group`'s cycles on each
    /// side: (edges on both sides) with each side's one-sided edges.
    func reproduces(_ group: [Cycle], union: Set<Key>, inside: [EdgeKey: Item], edges: EdgeSets) -> Bool {
        let both = edges.index.keys.filter { edge in
            edges.syntax[edge] != nil && union.contains(edge.source) && union.contains(edge.target)
        }
        return [CrossCheckReference.Side.index, .syntax].allSatisfy { side in
            let oneSided = inside.filter { $0.value.side == side }.map(\.key)
            let wanted = Set(group.filter { $0.side == side }.map(\.members))
            return Self.components(of: union, edges: Array(both) + oneSided) == wanted
        }
    }
}
