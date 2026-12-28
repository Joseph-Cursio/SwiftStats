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
    /// Its committer time, in seconds since 1970; nil when the commit holds
    /// none that git can read, as a damaged or badly imported one may.
    let time: Int?
    /// The first paragraph of its message, its lines joined by spaces
    /// (git's `%s`).
    let subject: String
    /// The rest of its message, as git gives it (`%b`): trailers included,
    /// usually ending in a line break, and empty when the message is only
    /// a subject.
    let body: String
    /// The files it changed in the package.
    let changes: [FileChange]
    /// The merge that brought it in, once the history has looked for it;
    /// nil for a commit made on the main line itself.
    var merge: MergeCommit?

    /// Its committer time, or 1970's start when that can't be read, so the
    /// commit counts as an old one.
    var timeOrEpoch: Int {
        time ?? 0
    }

    /// The warning that its committer time can't be read, or nil when it can.
    var dateWarning: String? {
        time == nil ? "git can't read the date of commit \(hash), so it counts as made in 1970" : nil
    }
}
