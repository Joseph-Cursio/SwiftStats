//
//  FallingCases.swift
//  SwiftStatsCore
//
//  The `case`s a `fallthrough` goes on from (PRD §7.8, issue 65). The
//  compiler counts a `case` by itself, plus the count it gave the
//  `fallthrough` of the one before it, so what is wrong in that count, such
//  as an error counted twice or a `repeat`'s `break`, is wrong here too.
//

import SwiftSyntax

/// Finds the `case`s that go on with another.
enum FallingCases {
    /// Finds a `fallthrough` of one `case`.
    private final class Finder: SyntaxVisitor {
        /// Whether one was found.
        private(set) var isFound = false

        override func visit(_: FallThroughStmtSyntax) -> SyntaxVisitorContinueKind {
            isFound = true
            return .skipChildren
        }

        // One in there goes on in that `switch`.
        override func visit(_: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        deinit {
            // Nothing to release: the finder holds only value types.
        }
    }

    /// The `case`s whose code can go on into `node`, a `case`, from the
    /// nearest: the one before it if a `fallthrough` ends it, and so on.
    static func into(_ node: SwitchCaseSyntax) -> [SwitchCaseSyntax] {
        var found: [SwitchCaseSyntax] = []
        var waiting = before(node)
        while waiting.isEmpty == false {
            let one = waiting.removeFirst()
            if fallsThrough(one), found.contains(one) == false {
                found.append(one)
                waiting += before(one)
            }
        }
        return found
    }

    /// The `case`s that can be the one before `node`, a `case` or an `#if`
    /// of some: more than one when an `#if` comes before it or holds it, as
    /// any of its branches, or none, may be compiled.
    private static func before(_ node: some SyntaxProtocol) -> [SwitchCaseSyntax] {
        guard let list = node.parent?.as(SwitchCaseListSyntax.self) else {
            return []
        }
        let (found, isAlways) = last(of: list.prefix { Syntax($0).id != node.id })
        // clause < clauses < `#if`
        let conditional = list.parent?.as(IfConfigClauseSyntax.self)?.parent?.parent?.as(IfConfigDeclSyntax.self)
        return isAlways ? found : found + (conditional.map(before) ?? [])
    }

    /// The `case`s that can be the last of `elements`, by which branches of
    /// the `#if`s among them are compiled, and whether one always is.
    private static func last(
        of elements: some BidirectionalCollection<SwitchCaseListSyntax.Element>
    ) -> (cases: [SwitchCaseSyntax], isAlways: Bool) {
        var found: [SwitchCaseSyntax] = []
        for element in elements.reversed() {
            switch element {
            case .switchCase(let one):
                return (found + [one], true)

            case .ifConfigDecl(let conditional):
                found += conditional.clauses.flatMap { clause in
                    clause.elements?.as(SwitchCaseListSyntax.self).map { last(of: $0).cases } ?? []
                }
            }
        }
        return (found, false)
    }

    /// Whether a `fallthrough` in `node` goes on with the next `case`.
    static func fallsThrough(_ node: SwitchCaseSyntax) -> Bool {
        let finder = Finder(viewMode: .sourceAccurate)
        finder.walk(node.statements)
        return finder.isFound
    }
}
