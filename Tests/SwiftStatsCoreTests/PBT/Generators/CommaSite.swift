//
//  CommaSite.swift
//  SwiftStatsCoreTests
//
//  One place in a real file where a trailing comma can be added or
//  removed, for P4.4 (design §4.2): before a `)`, `]` or `>` that closes
//  a list whose last element isn't followed by a comma, a comma goes
//  right after that element (before its trailing trivia); where a comma
//  already precedes the closer, it is removed.
//

@testable import SwiftStatsCore

/// One place a trailing comma can be added or removed.
struct CommaSite: Hashable, Sendable {
    /// What the edit does.
    enum Change: Hashable, Sendable, CaseIterable {
        /// Adds a comma.
        case addition
        /// Removes the comma there.
        case removal
    }

    /// What the edit does.
    let change: Change
    /// The offset, in the file's stored bytes, at which the comma goes or
    /// the comma removed starts.
    let offset: Int
    /// The text of the closer after the list: `)`, `]` or `>`.
    let closer: String
    /// The index, among the file's present tokens, of the token the comma
    /// follows (an addition) or of the comma (a removal).
    let token: Int
    /// Where the comma goes or is, as a record's range counts.
    let position: SourcePosition
    /// Whether some body or file-scope statement holds the place, as
    /// opposed to a signature, an attribute, a generic clause or a type.
    let isInBody: Bool
}
