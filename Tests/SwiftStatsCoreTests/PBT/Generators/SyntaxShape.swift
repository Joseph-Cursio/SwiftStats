//
//  SyntaxShape.swift
//  SwiftStatsCoreTests
//
//  What an edit must leave alone for it to count as trivia only (design
//  §3): a parse's tokens, each as its kind, its text and whether the
//  parser found it or made it up to recover, and the kinds of all its
//  nodes in pre-order. The tokens alone aren't enough: `f(x)` and
//  `f\n(x)` have the same tokens, but a `(` that starts a line opens a
//  tuple, not a call's arguments, so the node kinds differ.
//

import SwiftSyntax

/// A parse's tokens and node kinds, which a trivia-only edit keeps.
struct SyntaxShape: Equatable, Sendable {
    /// One token of a parse.
    struct Token: Equatable, Sendable {
        /// Its kind.
        let kind: TokenKind
        /// Its text.
        let text: String
        /// Whether it is in the source or was made up by the parser.
        let presence: SourcePresence
    }

    /// Collects the kind of every node it visits, tokens included, in the
    /// order it visits them: pre-order.
    private final class NodeKinds: SyntaxAnyVisitor {
        /// The kinds visited so far.
        var kinds: [SyntaxKind] = []

        override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
            kinds.append(node.kind)
            return .visitChildren
        }

        deinit {
            // Nothing to release.
        }
    }

    /// Every token of the parse, missing ones included, in order.
    let tokens: [Token]
    /// The kind of every node of the parse, missing ones included, in
    /// pre-order.
    let nodes: [SyntaxKind]

    /// The shape of `tree`.
    init(of tree: some SyntaxProtocol) {
        tokens = tree.tokens(viewMode: .all).map { token in
            Token(kind: token.tokenKind, text: token.text, presence: token.presence)
        }
        let walk = NodeKinds(viewMode: .all)
        walk.walk(tree)
        nodes = walk.kinds
    }
}
