//
//  WrapSite.swift
//  SwiftStatsCoreTests
//
//  One declaration of a real file that P4.9 wraps in `#if FLAG … #endif`
//  (design §4.2): where its text starts and ends, after its leading trivia
//  and before its trailing trivia, which tokens it spans, the span a
//  record inside it lies in, and what kind of declaration it is.
//

@testable import SwiftStatsCore

/// One declaration to wrap in an `#if` clause.
struct WrapSite: Hashable, Sendable {
    /// The offset, in the file's stored bytes, of the declaration's first
    /// byte, its attributes included.
    let start: Int
    /// The offset just past its last byte.
    let end: Int
    /// The index of its first token among the file's tokens.
    let firstToken: Int
    /// The index just past its last token.
    let endToken: Int
    /// Where it starts and where its last character is, as a record's
    /// range counts.
    let span: SourceSpan
    /// What kind of declaration it is: `func`, `init`, `deinit`,
    /// `subscript`, `var`, `struct`, `class`, `enum`, `actor`, `protocol`,
    /// `extension` or `other`.
    let kind: String
}
