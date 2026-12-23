//
//  CanonicalText.swift
//  SwiftStatsCore
//
//  Renders syntax as text that ignores comments and formatting, so a key
//  built from it survives reformatting. Tokens are joined with a space only
//  where Swift needs one (between two words) or where it reads better (after
//  `,` and `:`, around `->`, `=` and operators). An `&` between two types
//  and an `==` between the sides of a requirement are operators however
//  they were spaced (since 2026-12-22). Trailing commas are left out: one
//  before `)`, `>` or `]`, and one ending a `where` clause (decided
//  2026-12-01).
//

import SwiftSyntax

/// Formatting-independent text for syntax nodes.
enum CanonicalText {
    /// The node's tokens, joined by the canonical spacing rule.
    static func render(_ node: some SyntaxProtocol) -> String {
        render(tokens: node.tokens(viewMode: .sourceAccurate))
    }

    /// The tokens, joined by the canonical spacing rule. Missing tokens
    /// (inserted by the parser to recover from errors) are skipped.
    static func render(tokens: some Sequence<TokenSyntax>) -> String {
        var text = ""
        var previous: TokenKind?
        for token in significant(tokens) {
            let kind = spacingKind(of: token)
            if let previous, needsSpace(between: previous, and: kind) {
                text += " "
            }
            text += token.text
            previous = kind
        }
        return text
    }

    /// A `where` clause's text, without a comma ending it (decided
    /// 2026-12-01): `where T: Equatable,` reads as `where T: Equatable`,
    /// as a comma before `)`, `>` or `]` is left out.
    static func render(whereClause clause: GenericWhereClauseSyntax) -> String {
        var tokens = clause.tokens(viewMode: .sourceAccurate).filter { $0.presence == .present }
        if tokens.last?.tokenKind == .comma {
            tokens.removeLast()
        }
        return render(tokens: tokens)
    }

    /// The node's token texts joined by single spaces: the input to the body
    /// hash, where readability doesn't matter but formatting must not.
    static func tokenStream(_ node: some SyntaxProtocol) -> String {
        significant(node.tokens(viewMode: .sourceAccurate))
            .map(\.text)
            .joined(separator: " ")
    }

    /// The present tokens, without trailing commas: since SE-0439 a comma
    /// before `)`, `>` or `]` is a formatting choice, not code.
    private static func significant(_ tokens: some Sequence<TokenSyntax>) -> [TokenSyntax] {
        let present = tokens.filter { $0.presence == .present }
        return present.indices.compactMap { index in
            let token = present[index]
            if token.tokenKind == .comma, index + 1 < present.count {
                switch present[index + 1].tokenKind {
                case .rightAngle, .rightParen, .rightSquare:
                    return nil

                default:
                    break
                }
            }
            return token
        }
    }

    /// The kind the spacing rule reads `token` as: its own, but a binary
    /// operator for the `&` of a composition (`any P& Q`) and the `==` of a
    /// requirement (`T.Element ==Int`). Swift takes either with a space on
    /// one side only, and the parser then calls it a prefix or postfix
    /// operator, which is layout, not code (issue 116).
    private static func spacingKind(of token: TokenSyntax) -> TokenKind {
        switch token.tokenKind {
        case .postfixOperator(let text), .prefixOperator(let text):
            let joins = token.parent.map { parent in
                parent.is(CompositionTypeElementSyntax.self) || parent.is(SameTypeRequirementSyntax.self)
            }
            return joins == true ? .binaryOperator(text) : token.tokenKind

        case let kind:
            return kind
        }
    }

    /// Whether the canonical form puts a space between two adjacent tokens.
    private static func needsSpace(between previous: TokenKind, and next: TokenKind) -> Bool {
        if isWord(previous), isWord(next) {
            return true
        }
        if isSpaced(previous) || isSpaced(next) {
            return true
        }
        switch previous {
        case .colon, .comma:
            return true

        case .rightParen:
            // `(T) throws -> U`, `(Int) async`
            return isWord(next)

        default:
            return false
        }
    }

    /// Identifiers, keywords and literals: two in a row need a space.
    private static func isWord(_ kind: TokenKind) -> Bool {
        switch kind {
        case .dollarIdentifier, .floatLiteral, .identifier, .integerLiteral, .keyword, .wildcard:
            return true

        default:
            return false
        }
    }

    /// Tokens written with a space on both sides.
    private static func isSpaced(_ kind: TokenKind) -> Bool {
        switch kind {
        case .arrow, .binaryOperator, .equal:
            return true

        default:
            return false
        }
    }
}
