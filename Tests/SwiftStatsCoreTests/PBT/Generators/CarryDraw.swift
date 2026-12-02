//
//  CarryDraw.swift
//  SwiftStatsCoreTests
//
//  One drawn set of carry perturbations (design §5.1), as raw decisions any
//  carry's catalogue reads: a base and three to six picks. A catalogue of
//  `count` perturbations reads the picks as a Lehmer code: the k-th pick,
//  modulo the perturbations not yet taken, names one of them, so a set
//  holds distinct perturbations in drawn order whatever the picks, and a
//  pick shrunk toward 0 moves toward the catalogue's first perturbations.
//  The decisions don't depend on a catalogue's size, so one generator
//  serves the three carries (coverage, mutation, index).
//

import Testing

/// A base and the picks of a set of carry perturbations, as decisions.
struct CarryDraw: Sendable, Hashable, CustomTestStringConvertible {
    /// The raw decision a catalogue reads its base from, modulo its bases.
    let base: Int
    /// The raw picks, read as a Lehmer code by `indices(among:)`.
    let picks: [Int]

    /// The decisions, as numbers.
    var testDescription: String {
        "base \(base), picks \(picks)"
    }

    /// The base among `count` bases: the raw decision modulo `count`,
    /// which must be positive.
    func base(among count: Int) -> Int {
        base % count
    }

    /// The indices of a catalogue of `count` perturbations the picks name,
    /// distinct, in drawn order: each pick, modulo how many perturbations
    /// remain, names one of those not yet taken, in catalogue order. As many
    /// as there are picks, or `count` when that is fewer.
    func indices(among count: Int) -> [Int] {
        var remaining = Array(0..<count)
        var taken: [Int] = []
        for pick in picks where remaining.isEmpty == false {
            taken.append(remaining.remove(at: pick % remaining.count))
        }
        return taken
    }
}
