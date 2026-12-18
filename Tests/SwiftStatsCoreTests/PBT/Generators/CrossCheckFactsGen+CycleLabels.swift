//
//  CrossCheckFactsGen+CycleLabels.swift
//  SwiftStatsCoreTests
//
//  The labels `CrossCheckFactsGen+Cycles`' shapes give (M7b, design §6.2.5,
//  §6.3.1, §6.7). Each counts only with its own shape drawn, and only when
//  the reference's cycle items show it: two items whose keys tie on the
//  first member, with one size or with two; a cycle that matches in an
//  overlap group holding another one; an index cycle that lists two such
//  syntax cycles; two ends of a chain, in one group with no member in
//  common; and the three derivations of a kind, the one a shared key
//  waives and the two that leave a cycle unclassified although each member
//  has a rule.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// One cycle item, its key read back into members.
    private struct ListedCycle {
        /// Its side and kind.
        let side: CrossCheckReference.Side?
        let kind: CrossCheckReference.Kind
        /// Its members' parts, in code-point order.
        let members: [[String]]

        /// Its members' parts, `item` a cycle's.
        init(_ item: CrossCheckReference.Item) {
            side = item.side
            kind = item.kind
            let width = cyclePart(boltPlace).count
            members = stride(from: 0, to: item.key.count, by: width).map { start in
                Array(item.key[start..<(start + width)])
            }
        }

        /// Whether it shares a member with the cycle of `others`.
        func meets(_ others: Set<[String]>) -> Bool {
            others.isDisjoint(with: members) == false
        }
    }

    /// The label of two cycle items of one side and kind whose keys differ
    /// only after their first member and their size.
    static let tiedCycles = "two same-side cycles tied on the first member and size"
    /// The label of two cycle items of one side and kind with one first
    /// member, the larger first by its members and second by its size.
    static let tiedFirstMembers = "two same-side cycles of two sizes tied on the first member"
    /// The label of a cycle both sides hold in an overlap group with one of
    /// the syntax side's alone.
    static let matchedInGroup = "a cycle matched across an overlap group"
    /// The label of an index cycle item listing two syntax cycles whose keys
    /// tie on the first member.
    static let overlapOfTwo = "an index cycle over two syntax cycles"
    /// The label of an index cycle in one overlap group with a syntax cycle
    /// it shares no member with, the two cycles between them listed too.
    static let overlapChain = "an overlap group whose ends share no member"
    /// The sides a chain's cycles are on in turn, the index first.
    private static let chainSides = 2
    /// The label of a classed cycle whose overlap group's edges, merged
    /// under a shared key, make other components than its cycles.
    static let mergedComponents = "a shared-key cycle whose components differ"
    /// The label of an unclassified syntax cycle its stored edges don't
    /// close, alone in its group.
    static let staleCycle = "a stale syntax cycle"
    /// The label of an unclassified index cycle with a member the syntax
    /// side lacks, overlapping a stale syntax cycle.
    static let oneSidedMember = "a one-sided member whose components differ"
    /// Every label of this file.
    static let cycleLabels = [
        tiedCycles, tiedFirstMembers, matchedInGroup, overlapOfTwo, overlapChain, mergedComponents,
        staleCycle, oneSidedMember
    ]

    /// The parts of the key of the pool's type `place`.
    private static func cyclePart(_ place: Int) -> [String] {
        referenceKey(CrossCheckKey(pool[place])).parts
    }

    /// The cycle labels `drawn` reaches, given the reference's `items`.
    static func cycleLabels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        let listed = items.filter { $0.family == .cycles }.map(ListedCycle.init)
        switch drawn.added.form {
        case .absent:
            return []
        case .chain:
            let links = [boltPlace, nutPlace, cogPlace, framePlace, eclatPlace].map(cyclePart)
            let found = zip(links, links.dropFirst()).enumerated().allSatisfy { number, link in
                listed.contains { cycle in
                    cycle.side == (number.isMultiple(of: chainSides) ? .index : .syntax)
                        && cycle.meets([link.0]) && cycle.meets([link.1])
                }
            }
            return found ? [overlapChain] : []
        case .sharedKey:
            return sharedKeyLabels(drawn.added, listed: listed)
        case .stale:
            let found = listed.contains { cycle in
                cycle.side == .syntax && cycle.kind == .unclassified && cycle.meets([cyclePart(yakPlace)])
            }
            return found ? [staleCycle] : []
        case .oneSided:
            let found = listed.contains { cycle in
                cycle.side == .index && cycle.kind == .unclassified && cycle.meets([cyclePart(nutPlace)])
            }
            return found ? [oneSidedMember] : []
        }
    }

    /// The labels of `shape`, a shared key's, among the cycle items
    /// `listed`.
    private static func sharedKeyLabels(_ shape: CycleShape, listed: [ListedCycle]) -> Set<String> {
        let bolt = cyclePart(boltPlace)
        let through = listed.filter { $0.side == .syntax && $0.members.first == bolt }
        let outer = listed.filter { $0.meets([cyclePart(nutPlace)]) }
        var labels: Set<String> = []
        if let small = through.min(by: { $0.members.count < $1.members.count }),
           let large = through.last(where: { $0.members != small.members }), small.kind == large.kind {
            if small.members.count == large.members.count {
                labels.insert(tiedCycles)
            } else if precedes(large.members, small.members) {
                labels.insert(tiedFirstMembers)
            }
        }
        if shape.outer == .bothSides, outer.isEmpty, through.isEmpty == false {
            labels.insert(matchedInGroup)
        }
        if shape.outer == .indexOnly, outer.contains(where: { $0.side == .index }), through.count > 1 {
            labels.insert(overlapOfTwo)
        }
        if shape.outer != .absent, through.contains(where: { $0.kind != .unclassified }) {
            labels.insert(mergedComponents)
        }
        return labels
    }

    /// Whether the members `first` come before `second` by code points.
    private static func precedes(_ first: [[String]], _ second: [[String]]) -> Bool {
        first.joined().lexicographicallyPrecedes(second.joined()) { lhs, rhs in
            lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
        }
    }
}
