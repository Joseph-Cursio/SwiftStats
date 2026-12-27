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
    /// Something that can leave a block (`EarlyExits`), in no other such
    /// thing.
    enum Place: Hashable, Sendable {
        /// What leaves whenever it runs, which starts at `start`.
        case always(start: SourcePosition)
        /// The `try` that starts at `start`, which leaves when something
        /// under it throws. That shows where its code ends; `end` is nil
        /// when a macro there may hide it.
        case onError(start: SourcePosition, end: SourcePosition?)

        /// Where it starts.
        var start: SourcePosition {
            switch self {
            case .always(let start), .onError(let start, _):
                start
            }
        }
    }

    /// A statement that something in it can leave the block from.
    struct Exit: Hashable, Sendable {
        /// What can leave.
        let places: [Place]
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
    static let unknown = Self(levels: [], isOtherSide: false, repeating: [], testedBy: nil, isInBuilder: false)

    /// The blocks, innermost first.
    let levels: [Level]
    /// Whether the marker is in an `else` or the second side of a `?:`,
    /// which the compiler counts as what the first side leaves.
    let isOtherSide: Bool
    /// Where each `break` and `continue` is of a `repeat` before the marker.
    let repeating: [SourcePosition]
    /// Where the `for` or `while` starts that tests the marker's code on
    /// each turn, or the `do` whose `catch` tests it, if one does: the
    /// compiler works out what a `?:`'s first side or a call that threw
    /// leaves there from how often the loop began, which is too few, or from
    /// 0 in a `catch`.
    let testedBy: SourcePosition?
    /// Whether the function or closure around the marker can be a result
    /// builder's (`BuilderBar`): only there do the `levels` tell anything.
    let isInBuilder: Bool
}
