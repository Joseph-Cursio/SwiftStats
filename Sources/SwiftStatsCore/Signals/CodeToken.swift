//
//  CodeToken.swift
//  SwiftStatsCore
//
//  One token of a file, as divergent clones (PRD §8) compares code: its
//  text, which tells whether code is what it was, and its shape, which
//  tells whether two functions are alike whatever their names, numbers and
//  text. `true`, `false` and `nil` are keywords, and keep their text.
//

import SwiftSyntax

/// One token of a file.
struct CodeToken: Hashable, Sendable {
    /// What stands for any identifier in a shape.
    private static let anyName = "$name"
    /// What stands for any number, regex or line of string text in a shape.
    private static let anyLiteral = "$literal"

    /// Where it starts.
    let position: SourcePosition
    /// Its text.
    let text: String
    /// Its text, or what stands for any identifier or any such literal.
    let shape: String

    /// `token`, which starts at `position`.
    init(_ token: TokenSyntax, position: SourcePosition) {
        self.position = position
        text = token.text
        switch token.tokenKind {
        case .dollarIdentifier, .identifier:
            shape = Self.anyName

        case .floatLiteral, .integerLiteral, .regexLiteralPattern, .stringSegment:
            shape = Self.anyLiteral

        default:
            shape = token.text
        }
    }
}
