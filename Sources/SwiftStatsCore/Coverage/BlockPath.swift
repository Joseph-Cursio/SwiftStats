//
//  BlockPath.swift
//  SwiftStatsCore
//
//  The blocks around a crash marker whose statements must all run once the
//  block has begun (PRD §7.8, issue 65). In a result builder, such as a
//  SwiftUI view's body, the compiler gives the code after an `if` with no
//  `else` the count of its body, and works later counts out from that: an
//  `else`'s, a `?:`'s second side's, the code's after an outer `if`. Where
//  nothing can leave a block early, each statement in it ran as often as
//  the block began, so another count for one is the compiler's mistake.
//

/// The blocks around a crash marker, up to the first that the compiler
/// counts by itself.
struct BlockPath: Hashable, Sendable {
    /// A block, and the statement in it that holds the marker.
    struct Level: Hashable, Sendable {
        /// Where the block starts.
        let block: SourcePosition
        /// Where the statement starts.
        let statement: SourcePosition
    }

    /// Nothing to compare: some code can leave the function or closure
    /// early, or the marker has a counter of its own.
    static let unknown = Self(levels: [], isOtherSide: false)

    /// The blocks, innermost first.
    let levels: [Level]
    /// Whether the marker is in an `else` or the second side of a `?:`,
    /// which the compiler counts as what the first side leaves.
    let isOtherSide: Bool
}
