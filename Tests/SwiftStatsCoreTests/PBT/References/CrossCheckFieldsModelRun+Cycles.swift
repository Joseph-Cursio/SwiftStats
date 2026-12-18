//
//  CrossCheckFieldsModelRun+Cycles.swift
//  SwiftStatsCoreTests
//
//  The fields model's cycles: the M7b design's §6.2.5, with the fields
//  §6.6 gives them, their members in §6.7's key order. Facts under one key
//  are merged (§6.2), so cycles of one side with one member set are one.
//
//  A cycle with a member in a test target isn't compared. §6.2.5 doesn't
//  say it, but the index holds production types only, so each would be an
//  item, and §9.1's fixture has two test types that name each other and
//  lists that case as a `testModules` item alone.
//

/// Cycles.
extension CrossCheckFieldsModelRun {
    /// One side's cycle, by its members' keys.
    private struct Cycle: Hashable {
        /// Whether it is the index's.
        let isIndex: Bool
        /// The keys.
        let members: Set<CrossCheckReference.Key>

        /// Whether the two are on opposite sides and share a member.
        func overlaps(_ other: Self) -> Bool {
            isIndex != other.isIndex && members.isDisjoint(with: other.members) == false
        }
    }

    /// Whether the cycle `lhs` comes before `rhs` (§6.7): by the first
    /// member, then the size, then every member.
    private static func cyclePrecedes(
        _ lhs: [CrossCheckFieldsModel.Endpoint],
        _ rhs: [CrossCheckFieldsModel.Endpoint]
    ) -> Bool {
        let left = lhs.first?.parts ?? []
        let right = rhs.first?.parts ?? []
        if left != right {
            return CrossCheckFieldsModel.keyPrecedes(left, right)
        }
        if lhs.count != rhs.count {
            return lhs.count < rhs.count
        }
        return CrossCheckFieldsModel.keyPrecedes(lhs.flatMap(\.parts), rhs.flatMap(\.parts))
    }

    /// The cycles no cycle of the other side equals (§6.2.5), each with
    /// the other side's cycles in its overlap group.
    func cycleItems() -> [CrossCheckFieldsModel.Item] {
        overlapGroups().flatMap { group in
            group.compactMap { cycle -> CrossCheckFieldsModel.Item? in
                let others = group.filter { $0.isIndex != cycle.isIndex }.map(\.members)
                guard others.contains(cycle.members) == false else {
                    return nil
                }
                return .init(family: "cycles", side: cycle.isIndex ? "index" : "syntax", fields: [
                    "members": .endpoints(ordered(cycle.members)),
                    "overlapping": .cycles(others.map(ordered).sorted(by: Self.cyclePrecedes))
                ])
            }
        }
    }

    /// The overlap groups: the connected sets of cycles of both sides
    /// under `Cycle.overlaps`.
    private func overlapGroups() -> [[Cycle]] {
        let numbered = facts.indexTypes.filter { $0.cycle != nil }
        let onIndex = Dictionary(grouping: numbered, by: \.cycle).values.map { types in
            Cycle(isIndex: true, members: Set(types.map(\.key)))
        }
        let onSyntax = facts.syntaxCycles.map { Cycle(isIndex: false, members: Set($0.map(\.key))) }
        var waiting = Array(Set(onIndex + onSyntax)).filter { cycle in
            cycle.members.contains { testTargets.contains($0.module) } == false
        }
        var groups: [[Cycle]] = []
        while let first = waiting.popLast() {
            var group = [first]
            var reached = 0
            while reached < group.count {
                let current = group[reached]
                group += waiting.filter(current.overlaps)
                waiting.removeAll(where: current.overlaps)
                reached += 1
            }
            groups.append(group)
        }
        return groups
    }

    /// The endpoints of `keys` in key order (§6.6, §6.7).
    private func ordered(_ keys: Set<CrossCheckReference.Key>) -> [CrossCheckFieldsModel.Endpoint] {
        keys.map(endpoint).sorted { CrossCheckFieldsModel.keyPrecedes($0.parts, $1.parts) }
    }
}
