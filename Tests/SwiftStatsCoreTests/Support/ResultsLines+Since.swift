//
//  ResultsLines+Since.swift
//  SwiftStatsCoreTests
//
//  A `--since` run's `since` for `ResultsLines`' headers (M6, design §2
//  item 11), shaped as SwiftMutator b16642de writes it: the revision as
//  given, the commit it names, the merge base, and the Swift files that
//  changed with their hashes, sorted by path.
//

extension ResultsLines {
    /// What a `--since` run chose, for a header's `since`.
    struct Since {
        /// The revision as given.
        var ref = "main"
        /// The commit it names.
        var commit = ResultsLines.sinceCommit
        /// The merge base of that commit and HEAD.
        var mergeBase = ResultsLines.sinceCommit
        /// The Swift files that changed, each with its hash, written sorted
        /// by path.
        var files: [String: String] = [:]
    }

    /// The commit a `since` names by default.
    static let sinceCommit = "b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2"

    /// The `since` `since` describes, as SwiftMutator writes it: its files
    /// sorted by path.
    static func sinceObject(_ since: Since) -> [String: Any] {
        [
            "changedLines": false,
            "commit": since.commit,
            "files": since.files.keys.sorted().map { path in
                ["path": path, "sha256": since.files[path] ?? ""]
            },
            "mergeBase": since.mergeBase,
            "ref": since.ref
        ]
    }
}
