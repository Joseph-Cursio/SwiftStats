//
//  CrossCheckCauseDraft.swift
//  SwiftStatsCoreTests
//
//  Which causes of a family group are planted in a `CrossCheckWorld`, and
//  where, as decisions. Numbers are places in lists that depend on the world
//  or the group, taken modulo their counts.
//

/// The causes to plant, as decisions.
struct CrossCheckCauseDraft: Hashable, Sendable {
    /// How many causes, and whether they share an item.
    enum Shape: CaseIterable, Hashable, Sendable {
        /// Two causes on different items.
        case apart
        /// No cause.
        case absent
        /// One cause.
        case one
        /// Two causes on one item.
        case together
    }

    /// How many causes, and whether they share an item.
    let shape: Shape
    /// The first cause.
    let first: Int
    /// The second.
    let second: Int
    /// The first cause's site, or the one both share.
    let firstSite: Int
    /// The second cause's site.
    let secondSite: Int
    /// Whether a cause about one type changes the referring one. Of two on
    /// one item the second changes the other.
    let changesSource: Bool
    /// Whether an import is of a target of the scan, where one can be.
    let prefersTargets: Bool
}
