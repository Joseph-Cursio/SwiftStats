//
//  OwnCounter.swift
//  SwiftStatsCore
//
//  The parts of an expression that may have a counter of their own (PRD
//  §7.8, issue 65): the first side of a `?:`, an `async let`'s value, and an
//  autoclosure, which the right side of an operator such as `??` and a
//  call's argument can be. That counter goes up only when the code is
//  entered, so nothing before it can have skipped a crash marker in it. The
//  source doesn't say which operands and arguments are autoclosures, nor,
//  before operators are folded, where an operand ends: `b + c!` is on the
//  right of `??` in `a ?? b + c!`, but `b == c!` isn't in `a ?? b == c!`. The
//  export does, as it has a region that starts with the code. A `?:`'s
//  second side has none: the compiler works its count out as what the first
//  leaves.
//

import SwiftSyntax

/// Code around a marker that has a counter of its own if a region starts
/// with it.
struct OwnCounter {
    /// The operands, the `?:` or whatever else the code is in.
    let holder: Syntax
    /// Where the code starts.
    let start: AbsolutePosition

    /// Those around `node`, innermost first, up to `isBound`, which holds
    /// for what has its own region anyway.
    static func all(around node: Syntax, until isBound: (Syntax) -> Bool) -> [Self] {
        var found: [Self] = []
        var child = node
        while let parent = child.parent, isBound(child) == false {
            found += firsts(before: child, in: parent)
                .map { Self(holder: parent, start: $0.positionAfterSkippingLeadingTrivia) }
            child = parent
        }
        return found
    }

    /// What the code in `parent` that holds `child` and may have a counter
    /// of its own can start with, from the nearest.
    private static func firsts(before child: Syntax, in parent: Syntax) -> [Syntax] {
        switch parent.kind {
        case .exprList where parent.parent?.is(SequenceExprSyntax.self) == true:
            let elements = parent.children(viewMode: .sourceAccurate).prefix { $0.position <= child.position }
            return zip(elements, elements.dropFirst())
                .filter { $0.0.is(BinaryOperatorExprSyntax.self) }
                .map(\.1)
                .reversed()

        case .initializerClause:
            return ErrorCover.isAsyncValue(child) ? [child] : []

        case .labeledExpr, .unresolvedTernaryExpr:
            return [child]

        default:
            return []
        }
    }
}
