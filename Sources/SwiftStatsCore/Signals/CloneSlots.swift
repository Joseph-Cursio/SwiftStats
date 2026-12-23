//
//  CloneSlots.swift
//  SwiftStatsCore
//
//  How the units of a clone class's copies pair up for divergent clones
//  (PRD §8). Copies of the same structure pair by position. Near misses
//  that hold several functions pair them by signature, and the tool says
//  only that the copies as wholes are close: two visitors can share most
//  of their methods and have a `visit(_:)` each that does something else.
//  So functions paired by signature stand together only when they are
//  alike themselves (issue 38).
//

/// Pairs the units of a clone class's copies.
enum CloneSlots {
    /// The slots of a class's copies, each with a unit of every copy, in
    /// copy order, or nil for a copy with none in it: by position for
    /// subtree and sequence classes whose copies have equal unit counts;
    /// else, when a copy has several units, by signature, split into the
    /// units that `code` shows to be alike; else one slot of each copy's unit.
    static func slots(_ pass: CloneClass.Pass, copies: [[CopyUnit]], code: CopyCode) -> [[CopyUnit?]] {
        if let count = positions(pass, copies: copies) {
            return (0..<count).map { position in copies.map { $0[position] } }
        }
        guard copies.contains(where: { $0.count > 1 }) else {
            return [copies.map(\.first)]
        }
        return bySignature(copies).flatMap { slot in split(slot, code: code) }
    }

    /// The units that `slots` compares to see which are alike, slot by
    /// slot: those paired by signature.
    static func compared(_ pass: CloneClass.Pass, copies: [[CopyUnit]]) -> [[CopyUnit]] {
        guard positions(pass, copies: copies) == nil, copies.contains(where: { $0.count > 1 }) else {
            return []
        }
        return bySignature(copies)
    }

    /// How many units each copy has when they pair by position; nil when
    /// they don't.
    private static func positions(_ pass: CloneClass.Pass, copies: [[CopyUnit]]) -> Int? {
        let counts = Set(copies.map(\.count))
        return pass != .nearMiss && counts.count == 1 ? counts.first : nil
    }

    /// The units of one signature, one per copy in copy order; a unit
    /// without one partner in every other copy takes no slot.
    private static func bySignature(_ copies: [[CopyUnit]]) -> [[CopyUnit]] {
        guard let first = copies.first else {
            return []
        }
        let units = copies.map { copy in Dictionary(grouping: copy, by: \.unit.signature) }
        return first
            .map { unit in
                units.compactMap { bySignature -> CopyUnit? in
                    guard let found = bySignature[unit.unit.signature], found.count == 1 else {
                        return nil
                    }
                    return found[0]
                }
            }
            .filter { $0.count == copies.count }
    }

    /// `slot` split into slots whose units are alike, each unit with one of
    /// the others at least: a unit alike to none is alone in its slot.
    private static func split(_ slot: [CopyUnit], code: CopyCode) -> [[CopyUnit?]] {
        var groups: [[Int]] = []
        for (index, unit) in slot.enumerated() {
            let near = groups.filter { group in
                group.contains { code.areAlike(slot[$0].unit, unit.unit) }
            }
            groups = groups.filter { near.contains($0) == false } + [near.flatMap(\.self) + [index]]
        }
        return groups.map { group in
            slot.indices.map { group.contains($0) ? slot[$0] : nil }
        }
    }
}
