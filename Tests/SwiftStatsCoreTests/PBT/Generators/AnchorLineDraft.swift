//
//  AnchorLineDraft.swift
//  SwiftStatsCoreTests
//
//  One line of a P6.5 snippet, as decisions (design §4.3): a statement
//  (`let <name> = <operand>`, then up to two more operands, each after an
//  operator), a continuation of the statement before it (an operator
//  starting the line, then operands and operators in turn), a comment, or
//  a blank line; its indent; the trivia between its tokens; and what
//  follows its last token. Every choice is an index into one of
//  `AnchorGen`'s pools, so a failure shrinks toward a short statement of
//  plain ASCII tokens.
//

/// One line of an anchoring snippet, as decisions.
struct AnchorLineDraft: Sendable, Hashable {
    /// What a line holds.
    enum Kind: Sendable, Hashable, CaseIterable {
        /// Its indent alone.
        case blank
        /// A comment alone, after its indent.
        case comment
        /// An operator, then operands and operators in turn, continuing
        /// the statement before it.
        case continuation
        /// `let`, a name, `=`, then operands and operators in turn.
        case statement
    }

    /// What the line holds; a continuation before any statement is a
    /// statement.
    let kind: Kind
    /// A statement's name, in `AnchorGen.names`.
    let name: Int
    /// Its operands, in `AnchorGen.operands`, one to three.
    let operands: [Int]
    /// The operators before each operand after the first, and a
    /// continuation's first, in `AnchorGen.operators`.
    let operators: [Int]
    /// The trivia between each two tokens, in turn, in `AnchorGen.gaps`.
    let gaps: [Int]
    /// What follows the last token, in `AnchorGen.tails`.
    let tail: Int
    /// A comment line's comment, in `AnchorGen.comments`.
    let comment: Int
    /// The line's indent, in `AnchorGen.indents`.
    let indent: Int
}
