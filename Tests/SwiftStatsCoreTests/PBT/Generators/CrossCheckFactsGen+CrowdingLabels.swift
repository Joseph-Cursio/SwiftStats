//
//  CrossCheckFactsGen+CrowdingLabels.swift
//  SwiftStatsCoreTests
//
//  The labels `CrossCheckFactsGen+Crowding`'s two lines give (M7b, design
//  §6.3 row 13, erratum E11). Each counts only when an edge item shows
//  which record was read: with something beside `Fable`, when rule 13
//  classes `Fable`'s index edge or `Mote`'s syntax edge, which it does only
//  for an owner that stands on `Fable`'s own record; and with a record for
//  each `Collector`, when `Leaf`'s syntax edge has a kind after rule 13's
//  although their index edge reaches the same type, since neither of them is
//  its owner.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of `Mote`'s local placement with each neighbour.
    static let neighbourLabels: [Neighbour: String] = [
        .extensionBefore: "an extension's record left of its type's",
        .localBefore: "a local type's record left of its namesake's",
        .namesakeBefore: "a record of a type's last name left of the type's",
        .respelledAfter: "a record not named as its type's path right of another type's"
    ]
    /// The label of `Leaf`'s edge when neither `Collector` is its owner.
    static let apartLabel = "two local types of one path on one line"
    /// Every label of this file.
    static let crowdingLabels = neighbourLabels.values.sorted() + [apartLabel]

    /// The crowding labels `drawn` reaches, given the reference's `items`.
    static func crowdingLabels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        let crowding = drawn.crowding
        let held = Set(drawn.facts.syntaxTypes.map(\.identity))
        let kinds = Dictionary(items.filter { $0.family == .edges }.map { item in
            ([item.side?.rawValue ?? ""] + item.key, item.kind)
        }) { first, _ in first }
        var labels: Set<String> = []
        if let label = neighbourLabels[crowding.neighbour],
           crowding.neighbour != .respelledAfter || held.contains(pool[elementPlace]) {
            let placed = pairKinds(motePair, of: drawn.reference, kinds: kinds).contains { pair in
                pair.index == .localTypePlacement || pair.syntax == .localTypePlacement
            }
            if placed {
                labels.insert(label)
            }
        }
        if crowding.apart, held.isSuperset(of: [pool[firstCollector], pool[secondCollector]]) {
            let unowned = pairKinds(leafPair, of: drawn.reference, kinds: kinds).contains { pair in
                guard pair.index != nil, let kind = pair.syntax else {
                    return false
                }
                return kind.rank > CrossCheckReference.Kind.localTypePlacement.rank
            }
            if unowned {
                labels.insert(apartLabel)
            }
        }
        return labels
    }

    /// For each syntax edge of `pair`'s local type in `facts`, the kinds
    /// `kinds` gives its own item and its owner's index edge to the same
    /// type; nil where there is no item.
    private static func pairKinds(
        _ pair: (local: Int, owner: Int),
        of facts: CrossCheckReference.Facts,
        kinds: [[String]: CrossCheckReference.Kind]
    ) -> [(index: CrossCheckReference.Kind?, syntax: CrossCheckReference.Kind?)] {
        let local = referenceIdentity(pool[pair.local], in: CrossCheckFacts())
        let owner = referenceKey(CrossCheckKey(pool[pair.owner])).parts
        return facts.syntaxEdges.filter { $0.source == local }.map { edge in
            let target = edge.target.key.parts
            return (kinds[["index"] + owner + target], kinds[["syntax"] + local.key.parts + target])
        }
    }
}
