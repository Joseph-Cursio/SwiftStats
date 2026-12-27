//
//  BuilderBar.swift
//  SwiftStatsCore
//
//  Whether a function or closure can be a result builder's, by the
//  statements in it (PRD §7.8, issue 65). Swift takes no `guard`, `while`,
//  `repeat`, `defer`, `catch`, `break`, `continue` or `fallthrough` in one,
//  and a `return` keeps the builder from being used. Only a builder has the
//  wrong counts after an `if` that `BlockPath` shows.
//

import SwiftSyntax

/// Finds a statement that no result builder's code has.
final class BuilderBar: SyntaxAnyVisitor {
    /// Those statements, and the `catch` of a `do`.
    private static let barred: Set<SyntaxKind> = [
        .returnStmt, .guardStmt, .whileStmt, .repeatStmt, .deferStmt, .catchClause, .breakStmt, .continueStmt,
        .fallThroughStmt
    ]
    /// Code with a body of its own, or that may not be compiled.
    private static let others: Set<SyntaxKind> = [
        .closureExpr, .functionDecl, .memberBlock, .accessorBlock, .ifConfigDecl
    ]

    /// Whether one was found.
    private var isFound = false

    /// Whether `body`, the braces of a function or closure, can be a result
    /// builder's.
    static func allows(_ body: Syntax) -> Bool {
        let finder = BuilderBar(viewMode: .sourceAccurate)
        body.children(viewMode: .sourceAccurate).forEach { finder.walk($0) }
        return finder.isFound == false
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        isFound = isFound || Self.barred.contains(node.kind)
        return isFound || Self.others.contains(node.kind) ? .skipChildren : .visitChildren
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
