//
//  HistoryCommit.swift
//  SwiftStatsCore
//
//  One commit and the package files it changed, as read from `git log`.
//

/// One commit and what it changed in the package.
struct HistoryCommit: Hashable, Sendable {
    /// The commit hash.
    let hash: String
    /// Its committer time, in seconds since 1970.
    let time: Int
    /// The first paragraph of its message, its lines joined by spaces
    /// (git's `%s`).
    let subject: String
    /// The rest of its message, as git gives it (`%b`): trailers included,
    /// usually ending in a line break, and empty when the message is only
    /// a subject.
    let body: String
    /// The files it changed in the package.
    let changes: [FileChange]
}
