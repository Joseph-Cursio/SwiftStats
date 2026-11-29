//
//  KeyParts.swift
//  SwiftStatsCoreTests
//
//  Where a file's keys are rendered from (PRD §6.1, design §4.2), for
//  P4.1's aimed trivia edits: a function's, an initialiser's or a
//  subscript's generic parameters, parameter types, effects, return type
//  and where clause; a computed property's pattern and type; and the
//  enclosing scopes every member's key holds, an `#if` clause's
//  condition (when the clause holds a declaration with a body) and an
//  extension's type and where clause (when it has members). Only the
//  tokens strictly inside a part count, its first token aside: trivia
//  before a part's first token is outside the text the part renders, so
//  a key rendered with its trivia would still not show it.
//

import SwiftSyntax

/// The tokens of a file strictly inside the syntax its keys are rendered
/// from.
struct KeyParts {
    /// Collects the parts of the keys of the declarations it visits.
    private final class Finder: SyntaxVisitor {
        /// The parts of a declaration's own key, in the order visited.
        var parts: [Syntax] = []
        /// The parts of the enclosing scopes members' keys hold: `#if`
        /// conditions and extension headers, in the order visited.
        var headers: [Syntax] = []

        /// Whether `clause` holds a declaration with a body, which gets a
        /// record whose key holds the clause's condition.
        static func holdsBody(_ clause: IfConfigClauseSyntax) -> Bool {
            let bodied: [SyntaxKind] = [
                .functionDecl, .initializerDecl, .deinitializerDecl, .subscriptDecl, .accessorBlock
            ]
            var pending = Array(clause.children(viewMode: .sourceAccurate))
            while let node = pending.popLast() {
                if bodied.contains(node.kind) {
                    return true
                }
                pending += node.children(viewMode: .sourceAccurate)
            }
            return false
        }

        /// Adds `nodes` that are present to the declaration parts.
        func add(_ nodes: [(any SyntaxProtocol)?]) {
            parts += nodes.compactMap { $0.map { Syntax(fromProtocol: $0) } }
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            add([node.genericParameterClause, node.signature.effectSpecifiers, node.signature.returnClause])
            add([node.genericWhereClause])
            add(node.signature.parameterClause.parameters.map(\.type))
            return .visitChildren
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            add([node.genericParameterClause, node.signature.effectSpecifiers, node.genericWhereClause])
            add(node.signature.parameterClause.parameters.map(\.type))
            return .visitChildren
        }

        override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            add([node.genericParameterClause, node.returnClause, node.genericWhereClause])
            add(node.parameterClause.parameters.map(\.type))
            return .visitChildren
        }

        override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
            if node.accessorBlock != nil {
                add([node.pattern, node.typeAnnotation?.type])
            }
            return .visitChildren
        }

        override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
            if let condition = node.condition, Self.holdsBody(node) {
                headers.append(Syntax(condition))
            }
            return .visitChildren
        }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            if node.memberBlock.members.isEmpty == false {
                headers.append(Syntax(node.extendedType))
                headers += [node.genericWhereClause].compactMap { $0.map { Syntax($0) } }
            }
            return .visitChildren
        }

        deinit {
            // Nothing to release.
        }
    }

    /// The indices, among the file's tokens in order, of those strictly
    /// inside a key part, enclosing scopes' included, ascending.
    let keyTokens: [Int]
    /// The indices of those strictly inside an `#if` condition or an
    /// extension header, ascending.
    let headerTokens: [Int]

    /// The key parts of `tree`.
    init(of tree: SourceFileSyntax) {
        let tokens = tree.tokens(viewMode: .sourceAccurate)
        let indices = Dictionary(uniqueKeysWithValues: tokens.enumerated().map { ($0.element.id, $0.offset) })
        let finder = Finder(viewMode: .sourceAccurate)
        finder.walk(tree)
        let inner = { (parts: [Syntax]) -> Set<Int> in
            Set(parts.flatMap { part in
                part.tokens(viewMode: .sourceAccurate).dropFirst().compactMap { indices[$0.id] }
            })
        }
        let headers = inner(finder.headers)
        headerTokens = headers.sorted()
        keyTokens = inner(finder.parts).union(headers).sorted()
    }
}
