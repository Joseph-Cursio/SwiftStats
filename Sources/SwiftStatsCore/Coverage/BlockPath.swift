//
//  BlockPath.swift
//  SwiftStatsCore
//
//  The blocks around a crash marker, by which the compiler's wrong counts
//  show (PRD §7.8, issue 65). In a result builder, such as a SwiftUI view's
//  body, it gives the code after an `if` with no `else` the count of its
//  body, and works later counts out from that: an `else`'s, a `?:`'s second
//  side's, the code's after an outer `if`. But a statement in a block ran as
//  often as the block began, or as the code after the last thing that left
//  the block early did. The code after a `repeat` it gives too low a count,
//  less by one for each `break` or `continue` of the `repeat`.
//

/// The blocks around a crash marker, up to the first that the compiler
/// counts by itself.
struct BlockPath: Hashable, Sendable {
    /// A statement that something in it can leave the block from.
    struct Exit: Hashable, Sendable {
        /// Where what can leave is (`EarlyExits`).
        let places: [SourcePosition]
        /// Whether a `do` in it catches errors.
        let isCatching: Bool
        /// Where the statement after it starts.
        let next: SourcePosition
    }

    /// A block, and the statement in it that holds the marker.
    struct Level: Hashable, Sendable {
        /// Where the block starts.
        let block: SourcePosition
        /// The statements before the marker's that can leave the block.
        let exits: [Exit]
        /// Where the marker's statement starts.
        let statement: SourcePosition
    }

    /// Nothing to compare: the marker has a counter of its own.
    static let unknown = Self(levels: [], isOtherSide: false, repeating: [])

    /// The blocks, innermost first.
    let levels: [Level]
    /// Whether the marker is in an `else` or the second side of a `?:`,
    /// which the compiler counts as what the first side leaves.
    let isOtherSide: Bool
    /// Where each `break` and `continue` is of a `repeat` before the marker.
    let repeating: [SourcePosition]
}
