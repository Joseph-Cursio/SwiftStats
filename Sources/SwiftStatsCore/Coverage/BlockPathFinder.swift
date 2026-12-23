//
//  BlockPathFinder.swift
//  SwiftStatsCore
//
//  Finds the blocks around a crash marker whose statements must all run
//  (`BlockPath`). A function or closure that something can leave early (a
//  `return`, `throw`, `break`, `continue`, `guard` or `try`) has none. A
//  builder's body has no `return`, since one turns the builder off.
//

import SwiftSyntax

/// Finds the block paths of one file's markers.
struct BlockPathFinder {
    /// Looks for code that can leave a function or closure early, leaving
    /// out the functions and closures in it.
    private final class Exits: SyntaxAnyVisitor {
        /// What can leave early.
        private static let kinds: Set<SyntaxKind> = [
            .returnStmt, .throwStmt, .breakStmt, .continueStmt, .guardStmt
        ]
        /// What has a body of its own.
        private static let bodies: Set<SyntaxKind> = [
            .closureExpr, .functionDecl, .accessorBlock, .memberBlock
        ]

        /// Whether any was found.
        private(set) var found = false

        override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
            let isExit = Self.kinds.contains(node.kind)
                || node.as(TryExprSyntax.self).map { $0.questionOrExclamationMark == nil } ?? false
            found = found || isExit
            return found || Self.bodies.contains(node.kind) ? .skipChildren : .visitChildren
        }

        deinit {
            // Nothing to release: the visitor holds only value types.
        }
    }

    /// Whether each function's or closure's statements, by their list, can
    /// be left early.
    private var exits: [SyntaxIdentifier: Bool] = [:]

    /// Whether the compiler counts the statements in `block`, whose
    /// parent is `owner`, by themselves.
    private static func isCounted(_ block: Syntax, in owner: Syntax) -> Bool {
        if let branch = owner.as(IfExprSyntax.self) {
            return Syntax(branch.body).id == block.id
        }
        return [.forStmt, .whileStmt, .repeatStmt, .catchClause].contains(owner.kind)
    }

    /// Whether `child` is an `else`, or the second side of a `?:` in the
    /// unfolded sequence `parent`.
    private static func isOtherSide(_ child: Syntax, in parent: Syntax) -> Bool {
        if let branch = parent.as(IfExprSyntax.self) {
            return branch.elseBody.map { Syntax($0).id } == child.id
        }
        return parent.is(ExprListSyntax.self) && parent.children(viewMode: .sourceAccurate)
            .prefix { $0.id != child.id }
            .contains { $0.is(UnresolvedTernaryExprSyntax.self) }
    }

    /// Whether `owner` holds the statements of a function or closure.
    private static func isBody(_ owner: Syntax) -> Bool {
        if owner.is(ClosureExprSyntax.self) || owner.is(AccessorBlockSyntax.self) {
            return true
        }
        guard owner.is(CodeBlockSyntax.self), let kind = owner.parent?.kind else {
            return false
        }
        return [.functionDecl, .accessorDecl, .initializerDecl, .deinitializerDecl].contains(kind)
    }

    /// The block path of the marker `node`; `position` places a node.
    mutating func path(of node: Syntax, position: (Syntax) -> SourcePosition) -> BlockPath {
        var levels: [BlockPath.Level] = []
        var isOtherSide = false
        var child = node
        while let parent = child.parent {
            if parent.is(UnresolvedTernaryExprSyntax.self) {
                // A `?:`'s first side has a counter of its own.
                return BlockPath(levels: levels, isOtherSide: isOtherSide)
            }
            isOtherSide = isOtherSide || Self.isOtherSide(child, in: parent)
            if let list = parent.as(CodeBlockItemListSyntax.self), let owner = parent.parent {
                let block = owner.is(SwitchCaseSyntax.self) ? list.first.map { Syntax($0) } ?? parent : owner
                levels.append(BlockPath.Level(block: position(block), statement: position(child)))
                if owner.is(SwitchCaseSyntax.self) || Self.isBody(owner)
                    || owner.parent.map({ Self.isCounted(owner, in: $0) }) == true {
                    return canLeave(from: parent) ? .unknown : BlockPath(levels: levels, isOtherSide: isOtherSide)
                }
            }
            child = parent
        }
        return .unknown
    }

    /// Whether something can leave the function or closure around `list`,
    /// statements in it, early; true for top-level code.
    private mutating func canLeave(from list: Syntax) -> Bool {
        var current = list
        while let parent = current.parent {
            if current.is(CodeBlockItemListSyntax.self), Self.isBody(parent) {
                return hasExit(in: current)
            }
            current = parent
        }
        return true
    }

    /// Whether something in `body`, a function's or closure's statements,
    /// can leave it early.
    private mutating func hasExit(in body: Syntax) -> Bool {
        if let known = exits[body.id] {
            return known
        }
        let visitor = Exits(viewMode: .sourceAccurate)
        visitor.walk(body)
        exits[body.id] = visitor.found
        return visitor.found
    }
}
