//
//  CrossCheckFactsGen+OwnerLabels.swift
//  SwiftStatsCoreTests
//
//  The labels `CrossCheckFactsGen+Owners`' shapes give, and the one of the
//  `Collector`s' line (M7b, design §6.3 row 13, erratum E5). Each counts
//  only with its own shape drawn, and only for the type that shape names.
//  `Wisp`'s asks for an edge item that rule 13 classes: its extended type is
//  the one step that gives it an owner, and the other `Quill` has no row
//  that could. The others have no owner, so no step decides; theirs ask for
//  an item whose kind comes after rule 13's, which rule 13 would take first
//  if the type with the index edge were the owner: that edge, or the local
//  type's own. With two keys on `Reed`'s record both keys' edges must be
//  such items, since a wrong owner may be either.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of each shape's local type.
    static let ownerFormLabels: [OwnerForm: String] = [
        .foreignExtension: "a local type in an extension of another target's type",
        .scopedExtension: "a local type in an extension of the file-scoped one of two namesakes",
        .localNamesake: "a local type in an extension named as another local type",
        .twoKeys: "a local type in a record two keys stand on",
        .twoKeysCompiled: "a local type in a record two keys stand on, in a method's nested function"
    ]
    /// The label of `Leaf` in the second `Collector`'s record.
    static let unheldLabel = "a local type in a record no key stands on"
    /// Every label of this file.
    static let ownerShapeLabels = ownerFormLabels.values.sorted() + [unheldLabel]

    /// The owner labels `drawn` reaches, given the reference's `items`.
    static func ownerLabels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        let kinds = Dictionary(items.filter { $0.family == .edges }.map { item in
            ([item.side?.rawValue ?? ""] + item.key, item.kind)
        }) { first, _ in first }
        var labels: Set<String> = []
        let shape = drawn.owners
        if let form = shape.form, let local = shape.local, let label = ownerFormLabels[form] {
            let found = shape.credited.map { owner in
                ownedKinds((local: local, owner: owner), into: shape.target, of: drawn.facts, kinds: kinds)
            }
            let shown = form == .scopedExtension
                ? found.allSatisfy { $0.contains(.localTypePlacement) }
                : found.allSatisfy { $0.contains(where: isAfterPlacement) }
            if shown {
                labels.insert(label)
            }
        }
        let crowding = drawn.crowding
        let held = Set(drawn.facts.syntaxTypes.map(\.identity))
        if crowding.apart, held.isSuperset(of: [pool[firstCollector], pool[secondCollector]]) {
            let pair = (local: leafPlace, owner: betaPlace)
            let found = ownedKinds(pair, into: crowding.apartTarget, of: drawn.facts, kinds: kinds)
            if found.contains(where: isAfterPlacement) {
                labels.insert(unheldLabel)
            }
        }
        return labels
    }

    /// Whether `kind` comes after rule 13's.
    private static func isAfterPlacement(_ kind: CrossCheckReference.Kind) -> Bool {
        kind.rank > CrossCheckReference.Kind.localTypePlacement.rank
    }

    /// The kinds rule 13 could give `pair`'s edges into the pool's type
    /// `target` when `pair`'s owner were the local type's: of the owner's
    /// index edge and of the local type's syntax edge, where `kinds` has
    /// them; none when `facts` lack either edge.
    private static func ownedKinds(
        _ pair: (local: Int, owner: Int),
        into target: Int,
        of facts: CrossCheckFacts,
        kinds: [[String]: CrossCheckReference.Kind]
    ) -> [CrossCheckReference.Kind] {
        let (local, owner, named) = (pool[pair.local], CrossCheckKey(pool[pair.owner]), CrossCheckKey(pool[target]))
        let isIndexed = facts.typeEdges.contains { row in
            row.source == owner && row.target == named && row.mask.contains(.edge)
        }
        guard isIndexed, facts.syntaxEdges.contains(where: { $0.source == local && $0.target == pool[target] }) else {
            return []
        }
        let parts = referenceKey(named).parts
        return [
            kinds[["index"] + referenceKey(owner).parts + parts],
            kinds[["syntax"] + referenceKey(CrossCheckKey(local)).parts + parts]
        ]
        .compactMap(\.self)
    }
}
