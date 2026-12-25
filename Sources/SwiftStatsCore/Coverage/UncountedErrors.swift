//
//  UncountedErrors.swift
//  SwiftStatsCore
//
//  Errors the compiler's coverage doesn't see (PRD §7.8, issue 65). It
//  starts a new region after a call that can throw, but not after a getter
//  that can, an `async let` or a `for try await` loop: the code after one of
//  those has the count of the code before it, though the error skipped it.
//  A body with a counter of its own (an `if`'s, a loop's, a `case`'s) is
//  counted right again. An error a `do` catches is counted twice after it,
//  once by the `do` and once by the `catch`, so what is left when something
//  else is taken off, as for an `else`, is too much. A `try` whose calls no
//  region follows is there for something it reads, unless one ends what a
//  `return` or a `try?` covers: no code is left there for a region.
//

import SwiftSyntax

/// Finds the errors that may have skipped a node its region counts.
struct UncountedErrors {
    /// Something that may throw uncounted.
    struct Cause: Hashable, Sendable {
        /// Something that no call can stand for: a getter that can throw,
        /// or a loop.
        static let certain = Self(
            start: SourcePosition(line: 0, column: 0),
            calls: [],
            end: SourcePosition(line: 0, column: 0)
        )

        /// Where the `try` over it starts.
        let start: SourcePosition
        /// Where the calls under the `try` end. A region that starts after
        /// one shows that the call threw instead.
        let calls: [SourcePosition]
        /// Where the code under the `try` ends, and so an operator there
        /// that can throw.
        let end: SourcePosition
    }

    /// What in a statement, or another node before a marker, may throw
    /// uncounted.
    private struct Thrown {
        /// What leaves the node, skipping the code after it.
        var leaving: [Cause] = []
        /// What a `do` in it catches, which has the code after it counted
        /// twice.
        var caught: [Cause] = []
        /// Whether anything can leave the node early.
        var canLeave = false
    }

    /// Finds what in a node may throw uncounted.
    private final class Finder: SyntaxVisitor {
        /// What was found.
        private(set) var thrown = Thrown()
        /// The node.
        private let node: Syntax
        /// Tells what a `try` throws.
        private let errors: UncountedErrors

        /// Creates a finder of what in `node` throws, by `errors`.
        init(in node: Syntax, errors: UncountedErrors) {
            self.node = node
            self.errors = errors
            super.init(viewMode: .sourceAccurate)
        }

        /// Whether an error in the `do` `statement` may still skip the code
        /// after it: no `catch` takes every error, or one can leave early.
        private func passesErrors(_ statement: DoStmtSyntax) -> Bool {
            let takesAll = statement.catchClauses.contains { clause in
                clause.catchItems.isEmpty || clause.catchItems.contains { item in
                    let pattern = item.pattern?.as(ValueBindingPatternSyntax.self)?.pattern
                    return item.whereClause == nil && pattern?.is(IdentifierPatternSyntax.self) == true
                }
            }
            let exits = EarlyExits(leaving: node)
            exits.walk(statement.catchClauses)
            return takesAll == false || exits.leaving.isEmpty == false
        }

        override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
            if node.questionOrExclamationMark != nil {
                return .skipChildren
            }
            thrown.leaving += errors.cause(under: node, before: nil).map { [$0] } ?? []
            return .visitChildren
        }

        override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
            thrown.leaving += node.tryKeyword == nil ? [] : [.certain]
            return .visitChildren
        }

        override func visit(_ node: DoStmtSyntax) -> SyntaxVisitorContinueKind {
            if passesErrors(node) {
                return .visitChildren
            }
            let body = Finder(in: Syntax(node.body), errors: errors)
            body.walk(node.body)
            thrown.caught += body.thrown.leaving + body.thrown.caught
            return .skipChildren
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

    /// A name or a member read under a `try`.
    private struct Read {
        /// The name, a member's without what it is read of.
        let name: String
        /// Whether it is a member's.
        let isMember: Bool
        /// Where the read ends.
        let end: AbsolutePosition
    }

    /// Finds the calls under a `try`, and what there reads a property.
    private final class Reads: SyntaxVisitor {
        /// Where each call ends.
        private(set) var calls: [AbsolutePosition] = []
        /// Whether a macro is used, whose calls the file doesn't show.
        private(set) var hasMacro = false
        /// Whether anything is awaited.
        private(set) var hasAwait = false
        /// Each name or member read.
        private(set) var reads: [Read] = []

        override func visit(_: AwaitExprSyntax) -> SyntaxVisitorContinueKind {
            hasAwait = true
            return .visitChildren
        }

        // Another `try` is judged by itself, with what it covers.
        override func visit(_: TryExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
            for element in node.elements.prefix(while: { $0.is(TryExprSyntax.self) == false }) {
                walk(element)
            }
            return .skipChildren
        }

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            calls.append(node.endPositionBeforeTrailingTrivia)
            return .visitChildren
        }

        override func visit(_ node: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
            calls.append(node.endPositionBeforeTrailingTrivia)
            return .visitChildren
        }

        override func visit(_: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
            hasMacro = true
            return .skipChildren
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
            let member = node.parent?.as(MemberAccessExprSyntax.self).flatMap { access in
                access.declName.id == node.id ? ExprSyntax(access) : nil
            }
            let read = member ?? ExprSyntax(node)
            if read.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id != read.id,
               case .identifier = node.baseName.tokenKind {
                let name = CallSignature.name(of: node.baseName)
                reads.append(
                    Read(name: name, isMember: member != nil, end: node.endPositionBeforeTrailingTrivia)
                )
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

    /// The names of the package's properties whose getter can throw.
    let getters: Set<String>
    /// Places some code.
    let position: (AbsolutePosition) -> SourcePosition
    /// What each node asked for throws.
    private var known: [SyntaxIdentifier: Thrown] = [:]

    /// Creates a finder for a file whose code `position` places, of a
    /// package where the properties called `getters` can throw when read.
    init(getters: Set<String>, position: @escaping (AbsolutePosition) -> SourcePosition) {
        self.getters = getters
        self.position = position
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

    /// The `try`s without `!`, after which an error would end the program,
    /// that `child` of `parent` is under. In an unfolded sequence, one
    /// covers all that follows it.
    private static func tries(over child: Syntax, in parent: Syntax) -> [TryExprSyntax] {
        var over = [parent]
        if parent.is(ExprListSyntax.self), parent.parent?.is(SequenceExprSyntax.self) == true {
            over = Array(parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id })
        }
        return over
            .compactMap { $0.as(TryExprSyntax.self) }
            .filter { $0.questionOrExclamationMark?.tokenKind != .exclamationMark }
    }

    /// The code under `expression`, a `try`.
    private static func code(under expression: TryExprSyntax) -> [Syntax] {
        let list = expression.parent.flatMap { $0.parent?.is(SequenceExprSyntax.self) == true ? $0 : nil }
        let following = list?.children(viewMode: .sourceAccurate).drop { $0.id != expression.id }.dropFirst()
        return [Syntax(expression.expression)] + (following.map(Array.init) ?? [])
    }

    /// Whether `end` is where a `return` or `throw` around `node` ends:
    /// there is no code left for a region after a call that ends it.
    private static func isLast(_ end: AbsolutePosition, around node: Syntax) -> Bool {
        var current = node.parent
        while let ancestor = current, ancestor.is(CodeBlockItemSyntax.self) == false {
            if ancestor.is(ReturnStmtSyntax.self) || ancestor.is(ThrowStmtSyntax.self) {
                return ancestor.endPositionBeforeTrailingTrivia == end
            }
            current = ancestor.parent
        }
        return false
    }

    /// What the compiler doesn't see that may have skipped `node`, a crash
    /// marker, though its region counts it.
    mutating func causes(skipping node: Syntax) -> [Cause] {
        // The mark comes after the expression it unwraps.
        let limit = node.endPositionBeforeTrailingTrivia
        var found: [Cause] = []
        // Whether the marker's count is what something else leaves of the
        // count before it.
        var isRest = false
        var child = node
        while let parent = child.parent, Self.bounds.contains(child.kind) == false,
              Self.isCounted(child, in: parent) == false {
            let tries = Self.tries(over: child, in: parent)
            found += tries.compactMap { cause(under: $0, before: limit) }
            // The other branch of an `if` ran only if this one didn't.
            let other = parent.as(IfExprSyntax.self).flatMap { branch in
                branch.elseBody.map { Syntax($0).id } == child.id ? Syntax(branch.body).id : nil
            }
            let earlier = parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }
            isRest = isRest || other != nil || tries.isEmpty == false
                || earlier.contains { $0.is(UnresolvedTernaryExprSyntax.self) }
            for sibling in earlier.reversed() where sibling.id != other && sibling.is(TryExprSyntax.self) == false {
                let thrown = thrown(in: sibling)
                found += thrown.leaving + (isRest ? thrown.caught : [])
                isRest = isRest || thrown.canLeave
            }
            child = parent
        }
        return found
    }

    /// What `node` throws.
    private mutating func thrown(in node: Syntax) -> Thrown {
        if let thrown = known[node.id] {
            return thrown
        }
        let finder = Finder(in: node, errors: self)
        finder.walk(node)
        let exits = EarlyExits(leaving: node)
        exits.walk(node)
        var thrown = finder.thrown
        thrown.canLeave = exits.leaving.isEmpty == false
        known[node.id] = thrown
        return thrown
    }

    /// What under `expression`, a `try`, that ends before `limit` if given
    /// may throw uncounted; nil for nothing. A getter of the package that
    /// can throw may, and so may an awaited `value`, a task's, or an awaited
    /// `async let`. Anything else read may when no call threw: something
    /// there does. When a call ends the code under a `try?`, or a `return`,
    /// no region would show it threw.
    private func cause(under expression: TryExprSyntax, before limit: AbsolutePosition?) -> Cause? {
        let code = Self.code(under: expression)
        let reads = Reads(viewMode: .sourceAccurate)
        code.forEach { reads.walk($0) }
        let earlier = reads.reads.filter { read in limit.map { read.end < $0 } != false }
        let throwing = reads.hasAwait ? getters.union([Self.taskValue]) : getters
        let waited = reads.hasAwait ? Self.asyncLets(before: Syntax(expression)) : []
        if earlier.contains(where: { ($0.isMember ? throwing : waited).contains($0.name) }) {
            return .certain
        }
        guard earlier.isEmpty == false, reads.hasMacro == false,
              reads.calls.contains(where: { Self.isLast($0, around: Syntax(expression)) }) == false else {
            return nil
        }
        let end = (code.last ?? Syntax(expression)).endPositionBeforeTrailingTrivia
        if expression.questionOrExclamationMark != nil, reads.calls.contains(end) {
            return nil
        }
        return Cause(
            start: position(expression.positionAfterSkippingLeadingTrivia),
            calls: reads.calls.map(position),
            end: position(end)
        )
    }
}
