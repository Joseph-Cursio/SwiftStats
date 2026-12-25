//
//  UncountedErrors+Reads.swift
//  SwiftStatsCore
//
//  What the code under a `try` calls and reads, by which `UncountedErrors`
//  tells what there may throw (PRD §7.8, issue 65).
//

import SwiftSyntax

extension UncountedErrors {
    /// A name or a member read under a `try`.
    struct Read {
        /// The name, a member's without what it is read of.
        let node: DeclReferenceExprSyntax
        /// Whether it is a member's.
        let isMember: Bool
        /// The call of what is read, if it is called at once. It is a
        /// function's name then, unless a property holds the function.
        let call: FunctionCallExprSyntax?
    }

    /// Finds the calls under a `try`, and what there reads a property.
    final class Reads: SyntaxVisitor {
        /// The standard library's operators, none of which throws an error
        /// of its own.
        private static let standardOperators: Set<String> = [
            "+", "-", "*", "/", "%", "&+", "&-", "&*", "+=", "-=", "*=", "/=", "%=", "&+=", "&-=", "&*=",
            "&", "|", "^", "~", "<<", ">>", "&<<", "&>>", "&=", "|=", "^=", "<<=", ">>=", "&<<=", "&>>=",
            "==", "!=", "<", ">", "<=", ">=", "===", "!==", "~=", "&&", "||", "!", "??", "..<", "..."
        ]

        /// Each call.
        private(set) var calls: [Syntax] = []
        /// Each macro used, whose calls the file doesn't show.
        private(set) var macros: [Syntax] = []
        /// Each operator that isn't the standard library's: a prefix or
        /// postfix one with its operand.
        private(set) var operators: [Syntax] = []
        /// Whether anything is awaited.
        private(set) var hasAwait = false
        /// Each name or member read.
        private(set) var reads: [Read] = []

        /// Finds those in `code`.
        init(in code: [Syntax]) {
            super.init(viewMode: .sourceAccurate)
            code.forEach { walk($0) }
        }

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
            calls.append(Syntax(node))
            return .visitChildren
        }

        override func visit(_ node: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
            calls.append(Syntax(node))
            return .visitChildren
        }

        override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
            macros.append(Syntax(node))
            return .skipChildren
        }

        override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
            add(node.operator, of: Syntax(node))
            return .visitChildren
        }

        override func visit(_ node: PrefixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
            add(node.operator, of: Syntax(node))
            return .visitChildren
        }

        override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
            add(node.operator, of: Syntax(node))
            return .visitChildren
        }

        /// Adds `node`, whose operator is `token`, unless that is the
        /// standard library's.
        private func add(_ token: TokenSyntax, of node: Syntax) {
            if Self.standardOperators.contains(token.text) == false {
                operators.append(node)
            }
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
            let member = node.parent?.as(MemberAccessExprSyntax.self).flatMap { access in
                access.declName.id == node.id ? ExprSyntax(access) : nil
            }
            let read = member ?? ExprSyntax(node)
            if node.parent?.is(KeyPathPropertyComponentSyntax.self) != true,
               case .identifier = node.baseName.tokenKind {
                let call = read.parent?.as(FunctionCallExprSyntax.self)
                let own = call?.calledExpression.id == read.id ? call : nil
                reads.append(Read(node: node, isMember: member != nil, call: own))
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
}
