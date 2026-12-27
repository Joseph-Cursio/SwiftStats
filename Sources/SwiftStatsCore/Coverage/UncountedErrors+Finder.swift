//
//  UncountedErrors+Finder.swift
//  SwiftStatsCore
//
//  Follows each error the compiler's coverage doesn't see to where it ends
//  up: out of the node it is thrown in, or in a `catch` there (PRD §7.8,
//  issue 65). A caught one is counted twice from its `do` on. That is no
//  harm by itself, as the code after the `do` did run, but once something
//  has left the node after it, the count says that the code after the node
//  ran when it may not have.
//

import SwiftSyntax

extension UncountedErrors {
    /// Finds what in a node may throw uncounted.
    final class Finder: SyntaxVisitor {
        /// What goes on with its next turn.
        private static let loops: Set<SyntaxKind> = [.forStmt, .whileStmt, .repeatStmt]

        /// What was found.
        private(set) var thrown: Thrown
        /// The node.
        private let node: Syntax
        /// Tells what a `try` throws.
        private let errors: UncountedErrors
        /// Whether the compiler starts no region after a call in the node.
        private let isUncounted: Bool
        /// What can leave the node early.
        private let exits: [Syntax]

        /// Creates a finder of what in `node` throws, by `errors`, in code
        /// that has no region after a call when it `isUncounted`.
        init(in node: Syntax, errors: UncountedErrors, isUncounted: Bool) {
            self.node = node
            self.errors = errors
            self.isUncounted = isUncounted
            exits = Self.exits(of: node, in: node)
            thrown = Thrown(canLeave: exits.isEmpty == false)
            super.init(viewMode: .sourceAccurate)
        }

        /// What in `code` can leave `node`, which holds it: no error that a
        /// `do` in `node` catches, nor a `guard`'s body that says how it
        /// leaves, which is found by itself.
        private static func exits(of code: Syntax, in node: Syntax) -> [Syntax] {
            let finder = EarlyExits(leaving: node)
            finder.walk(code)
            return finder.leaving.filter { exit in
                guard exit.is(CodeBlockSyntax.self) else {
                    return isError(exit) == false || isCaught(exit, in: node) == false
                }
                let jumps = EarlyExits(leaving: exit)
                jumps.walk(exit)
                return jumps.leaving.allSatisfy { $0.is(TryExprSyntax.self) }
            }
        }

        /// Whether `exit` leaves by an error.
        private static func isError(_ exit: Syntax) -> Bool {
            exit.is(ThrowStmtSyntax.self) || exit.is(TryExprSyntax.self)
        }

        /// Whether the errors of `thrower` stay in `node`: a `do` there
        /// catches them, or they are in a `defer` or an `async let`'s value.
        private static func isCaught(_ thrower: Syntax, in node: Syntax) -> Bool {
            var child = thrower
            while child.id != node.id, let parent = child.parent {
                if parent.is(DeferStmtSyntax.self) || ErrorCover.isAsyncValue(child) {
                    return true
                }
                if let statement = parent.as(DoStmtSyntax.self), Syntax(statement.body).id == child.id,
                   catchesAll(statement) {
                    return true
                }
                child = parent
            }
            return false
        }

        /// Whether a `catch` of `statement` takes every error.
        private static func catchesAll(_ statement: DoStmtSyntax) -> Bool {
            statement.catchClauses.contains { clause in
                clause.catchItems.isEmpty || clause.catchItems.contains { item in
                    let pattern = item.pattern?.as(ValueBindingPatternSyntax.self)?.pattern
                    return item.whereClause == nil && pattern?.is(IdentifierPatternSyntax.self) == true
                }
            }
        }

        /// Whether `jump`, a `break` or `continue` in `list`, has the count of
        /// the code around it, or one worked out from that: no body with a
        /// counter of its own holds it there.
        private static func isLoose(_ jump: Syntax, in list: Syntax) -> Bool {
            var child = jump
            while child.id != list.id, let parent = child.parent {
                if isCounted(child, in: parent) || child.is(SwitchCaseSyntax.self) || child.is(CatchClauseSyntax.self) {
                    return false
                }
                child = parent
            }
            return true
        }

        /// Follows the error `cause` outwards from `start`: what throws it,
        /// or `statement`, the `do` that caught it. After that the code is
        /// counted too often, up to a statement that always leaves: the
        /// compiler counts nothing after one. But a `break` or `continue` on
        /// the way takes that count to what comes after one of `targets`.
        private func follow(
            _ cause: Cause,
            from start: Syntax,
            caughtBy statement: DoStmtSyntax? = nil,
            to targets: [Syntax] = []
        ) {
            var cause = cause
            var targets = targets
            var child = start
            while child.id != node.id, let parent = child.parent {
                if let list = parent.as(CodeBlockItemListSyntax.self) {
                    targets += self.targets(from: child, in: list)
                    if isClosed(list) {
                        add(cause, goingOnAfter: targets)
                        return
                    }
                }
                if statement == nil, let catching = parent.as(DoStmtSyntax.self),
                   Syntax(catching.body).id == child.id {
                    let caught = Cause.through(cause, places: catching.catchClauses.map { clause in
                        errors.position(clause.body.positionAfterSkippingLeadingTrivia)
                    })
                    let catches = Syntax(catching.catchClauses)
                    if exits.contains(where: { Self.isError($0) == false && catches.range.contains($0.position) }) {
                        thrown.leaving.append(caught)
                    } else {
                        follow(caught, from: parent, caughtBy: catching, to: targets)
                    }
                    if Self.catchesAll(catching) {
                        guard Self.exits(of: catches, in: catches).contains(where: Self.isError) else {
                            return
                        }
                        cause = caught
                    }
                }
                child = parent
            }
            guard let statement else {
                thrown.leaving.append(cause)
                return
            }
            if exits.contains(where: { isAfter(statement, $0) }) {
                thrown.leaving.append(cause)
            } else {
                thrown.caught.append((cause, errors.position(statement.endPositionBeforeTrailingTrivia)))
                add(cause, goingOnAfter: targets)
            }
        }

        /// Records that the code after each of `targets` is counted too
        /// often for the error `cause`: that is above 0 rightly unless
        /// something else can leave from there, or does later.
        private func add(_ cause: Cause, goingOnAfter targets: [Syntax]) {
            for target in targets {
                if exits.contains(where: { target.range.contains($0.position) }) {
                    thrown.leaving.append(cause)
                } else {
                    thrown.caught.append((cause, errors.position(target.endPositionBeforeTrailingTrivia)))
                }
            }
        }

        /// Whether the last of the statements `list` always leaves them, and
        /// goes on nowhere in the node.
        private func isClosed(_ list: CodeBlockItemListSyntax) -> Bool {
            guard let last = list.last.map({ Syntax($0.item) }) else {
                return false
            }
            switch last.kind {
            case .returnStmt, .throwStmt:
                return true

            case .breakStmt, .continueStmt:
                return exits.contains { $0.id == last.id }

            default:
                return false
            }
        }

        /// What in the node the `break`s and `continue`s in `list` from
        /// `item` on end or go on with, but for those counted by themselves.
        private func targets(from item: Syntax, in list: CodeBlockItemListSyntax) -> [Syntax] {
            list.drop { Syntax($0).id != item.id }.flatMap { statement in
                let jumps = EarlyExits(leaving: Syntax(statement))
                jumps.walk(statement)
                return jumps.leaving.filter { jump in
                    [.breakStmt, .continueStmt].contains(jump.kind)
                        && exits.contains { $0.id == jump.id } == false && Self.isLoose(jump, in: Syntax(list))
                }
                .compactMap(EarlyExits.target)
            }
        }

        /// Whether some of what goes on after `statement` can leave by
        /// `exit`, and some not: `exit` is in a statement further on, in a
        /// `catch` around both or in a loop around `statement`, whose next
        /// turn can come to it.
        private func isAfter(_ statement: DoStmtSyntax, _ exit: Syntax) -> Bool {
            var current = Syntax(statement)
            // The innermost `case` left so far.
            var left: SwitchCaseSyntax?
            while current.id != node.id, let parent = current.parent {
                left = current.as(SwitchCaseSyntax.self) ?? left
                let holdsBoth = parent.range.contains(exit.position)
                if holdsBoth, Self.loops.contains(parent.kind) {
                    return true
                }
                if holdsBoth, current.endPosition <= exit.position {
                    switch parent.kind {
                    case .codeBlockItemList, .doStmt:
                        return true

                    case .switchCaseList where left.map(FallingCases.fallsThrough) == true:
                        return true

                    default:
                        // The other branch of an `if` or `switch`.
                        break
                    }
                }
                current = parent
            }
            return false
        }

        override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
            if node.questionOrExclamationMark != nil || ErrorCover.isHeld(Syntax(node), in: self.node) {
                return .skipChildren
            }
            errors.causes(under: ErrorCover(node), skipping: nil, since: nil, isUncounted: isUncounted)
                .forEach { follow($0, from: Syntax(node)) }
            return .visitChildren
        }

        override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
            if node.tryKeyword != nil {
                follow(.certain, from: Syntax(node))
            }
            return .visitChildren
        }

        // An `async let` throws where it is awaited.
        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            node.modifiers.contains { $0.name.tokenKind == .keyword(.async) } ? .skipChildren : .visitChildren
        }

        // No error leaves a `defer`, which runs after the code that follows.
        override func visit(_: DeferStmtSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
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
}
