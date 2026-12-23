//
//  DivergentMember.swift
//  SwiftStatsCore
//
//  A clone class of an earlier snapshot whose copies diverged since (PRD
//  §8): its diverging slots' units, changed and unchanged, and its score,
//  before nested members are folded into the ones holding them.
//

/// An earlier clone class with diverging slots.
struct DivergentMember {
    /// The class, in the earlier snapshot.
    let cloneClass: CloneClass
    /// Its copies with a unit in a diverging slot.
    let copies: Int
    /// The stripped lines of the units in its diverging slots, by how many
    /// units their slot holds.
    let linesBySlotSize: [Int: Int]
    /// The units in diverging slots that changed, one per family, in copy order.
    let changed: [CopyUnit]
    /// The units in diverging slots that didn't, one per family, in copy order.
    let unchanged: [CopyUnit]

    /// The stripped lines of the units in its diverging slots.
    var lines: Int {
        linesBySlotSize.values.reduce(0, +)
    }

    /// The diverging lines per copy beyond the first, each slot's over its
    /// own copies: a slot of alike functions can hold fewer than the class.
    var score: Double {
        linesBySlotSize.sorted { $0.key < $1.key }
            .reduce(0) { $0 + Double($1.value) / Double(max($1.key - 1, 1)) }
    }

    /// Where the class sorts among the strongest claims.
    var kind: CloneKind {
        CloneKind(pass: cloneClass.pass, exact: cloneClass.exact)
    }

    /// The families now of the changed units.
    var changedFamilies: Set<FamilyRef> {
        Set(changed.map(\.ref))
    }

    /// The families now of the unchanged units.
    var unchangedFamilies: Set<FamilyRef> {
        Set(unchanged.map(\.ref))
    }

    /// Whether this member's changed and unchanged families hold all of
    /// `other`'s: members holding each other have equal sets.
    func holds(_ other: Self) -> Bool {
        other.changedFamilies.isSubset(of: changedFamilies) && other.unchangedFamilies.isSubset(of: unchangedFamilies)
    }
}
