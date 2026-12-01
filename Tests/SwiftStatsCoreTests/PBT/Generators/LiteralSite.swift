//
//  LiteralSite.swift
//  SwiftStatsCoreTests
//
//  A literal of a corpus file that P4.5 may change (`LiteralEditGen`),
//  and the text it changes to: an integer or a float gains a digit `1`, a
//  segment of a one-line string literal gains an `x`, and a Boolean
//  becomes the other. Where it is is kept both as an offset into the
//  file's stored bytes and as the line and column a record's range uses
//  (UTF-8 columns from 1, line 1's counting a byte order mark's bytes),
//  with whether it lies in a file-scope statement, of which kind, and
//  whether in a file-scope `#if` clause.
//

@testable import SwiftStatsCore

/// A literal of a corpus file and what it changes to.
struct LiteralSite: Hashable, Sendable {
    /// What kind of literal it is.
    enum Kind: Hashable, Sendable, CaseIterable {
        /// `true` or `false`.
        case boolean
        /// A float literal.
        case float
        /// An integer literal.
        case integer
        /// A segment of a one-line string literal.
        case string
    }

    /// What kind of literal it is.
    let kind: Kind
    /// The offset of its first byte in the file's stored bytes.
    let offset: Int
    /// Its text.
    let text: String
    /// The text it changes to.
    let replacement: String
    /// Where it starts, as a record's range counts.
    let position: SourcePosition
    /// Whether a file-scope statement holds it, whose hash the file's
    /// top-level code record holds.
    let isTopLevel: Bool
    /// Whether that file-scope statement is a macro expansion
    /// (`#warning(…)`), which the top-level code record doesn't hold.
    let isInFileScopeMacro: Bool
    /// Whether that file-scope statement is an expression other than a
    /// macro expansion (a call, an assignment, a closure called in place),
    /// not a loop, `if`, `guard`, `switch` or other statement.
    let isInFileScopeExpression: Bool
    /// Whether that file-scope statement lies in a clause of a file-scope
    /// `#if`.
    let isInFileScopeClause: Bool
}
