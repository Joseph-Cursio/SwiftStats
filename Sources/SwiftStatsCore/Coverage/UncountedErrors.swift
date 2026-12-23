//
//  UncountedErrors.swift
//  SwiftStatsCore
//
//  Errors the compiler's coverage doesn't see (PRD §7.8, issue 65). It
//  starts a new region after a call that can throw, but not after a getter
//  that can, an `async let` or a `for try await` loop: the code after one of
//  those has the count of the code before it, though the error skipped it.
//  A body with a counter of its own (an `if`'s, a loop's, a `case`'s) is
//  counted right again.
//

import SwiftSyntax

/// Finds the errors that may have skipped a node its region counts.
enum UncountedErrors {
    /// Finds the first place in some code that can throw uncounted.
    private final class Finder: SyntaxVisitor {
        /// Whether something that ends before `limit` can throw uncounted.
        private(set) var found = false
        /// What starts here or later comes too late.
        private let limit: AbsolutePosition

        /// Creates a finder of what ends before `limit`.
        init(before limit: AbsolutePosition) {
            self.limit = limit
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
            if node.questionOrExclamationMark != nil {
                return .skipChildren
            }
            found = found || UncountedErrors.canThrow(node, before: limit)
            return .visitChildren
        }

        override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
            found = found || (node.tryKeyword != nil && node.endPosition <= limit)
            return .visitChildren
        }

        // What a `do` catches skips nothing after it.
        override func visit(_ node: DoStmtSyntax) -> SyntaxVisitorContinueKind {
            node.catchClauses.isEmpty ? .visitChildren : .skipChildren
        }

        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        deinit {
            // Nothing to release: the finder holds only value types.
        }
    }

    /// Finds the calls in an expression, and what in it reads a property.
    private final class Reads: SyntaxVisitor {
        /// Whether anything is called.
        private(set) var hasCall = false
        /// Whether anything is awaited.
        private(set) var hasAwait = false
        /// Where each name or member read ends, and whether it is a member
        /// named as a task's `value` is.
        private(set) var reads: [(isTaskValue: Bool, end: AbsolutePosition)] = []

        override func visit(_: AwaitExprSyntax) -> SyntaxVisitorContinueKind {
            hasAwait = true
            return .visitChildren
        }

        override func visit(_: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            hasCall = true
            return .visitChildren
        }

        override func visit(_: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
            hasCall = true
            return .visitChildren
        }

        override func visit(_: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
            hasCall = true
            return .skipChildren
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
            let member = node.parent?.as(MemberAccessExprSyntax.self).flatMap { access in
                access.declName.id == node.id ? access : nil
            }
            let read = member.map { ExprSyntax($0) } ?? ExprSyntax(node)
            if read.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id != read.id {
                let isTaskValue = member != nil && node.baseName.text == UncountedErrors.taskValue
                reads.append((isTaskValue, node.endPositionBeforeTrailingTrivia))
            }
            return .visitChildren
        }

        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        deinit {
            // Nothing to release: the collector holds only value types.
        }
    }

    /// The name of the getter that waits for a task, and throws its error.
    private static let taskValue = "value"
    /// What an error can't leave, or that has a counter of its own.
    private static let bounds: [SyntaxKind] = [
        .closureExpr, .functionDecl, .initializerDecl, .deinitializerDecl, .accessorDecl, .accessorBlock,
        .memberBlockItem, .catchClause, .switchCase
    ]

    /// Whether an error the compiler doesn't see may have skipped `node`, a
    /// crash marker, though its region counts it.
    static func maySkip(_ node: Syntax) -> Bool {
        // The mark comes after the expression it unwraps.
        let limit = node.endPositionBeforeTrailingTrivia
        var child = node
        while let parent = child.parent, bounds.contains(child.kind) == false, isCounted(child, in: parent) == false {
            if let expression = parent.as(TryExprSyntax.self), expression.questionOrExclamationMark == nil,
               canThrow(expression, before: limit) {
                return true
            }
            // The other branch of an `if` ran only if this one didn't.
            let other = parent.as(IfExprSyntax.self).flatMap { branch in
                branch.elseBody.map { Syntax($0).id } == child.id ? Syntax(branch.body).id : nil
            }
            for sibling in parent.children(viewMode: .sourceAccurate).prefix(while: { $0.id != child.id })
            where sibling.id != other {
                let finder = Finder(before: limit)
                finder.walk(sibling)
                if finder.found {
                    return true
                }
            }
            child = parent
        }
        return false
    }

    /// Whether `child` is a body the compiler gives a counter of its own.
    private static func isCounted(_ child: Syntax, in parent: Syntax) -> Bool {
        guard child.is(CodeBlockSyntax.self) else {
            return false
        }
        if let branch = parent.as(IfExprSyntax.self) {
            return Syntax(branch.body).id == child.id
        }
        return [.forStmt, .whileStmt, .repeatStmt, .guardStmt].contains(parent.kind)
    }

    /// Whether something in `expression`, a `try`, that ends before `limit`
    /// may throw uncounted: anything it reads when it calls nothing, since
    /// something in it throws, and else a task's awaited `value`.
    private static func canThrow(_ expression: TryExprSyntax, before limit: AbsolutePosition) -> Bool {
        let reads = Reads(viewMode: .sourceAccurate)
        reads.walk(expression.expression)
        return reads.reads.contains { read in
            read.end < limit && (reads.hasCall == false || (reads.hasAwait && read.isTaskValue))
        }
    }
}
