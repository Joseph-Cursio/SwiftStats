//
//  GitReader+CheckoutList.swift
//  SwiftStatsCore
//
//  The folders of a repository that are checkouts of their own (issue 63):
//  its submodules, from its index, and its untracked nested repositories,
//  from its untracked files, which name one by its folder alone. Each is
//  strictly below the folder listed. In a folder whose `.git` git doesn't
//  accept, git answers for the repository around it and lists the folder
//  itself, as `./`; that entry is dropped, or a reader going from checkout
//  to checkout would come back to the same one without end. Only the names
//  asked for are read as text, so another file's odd one spoils nothing.
//  The caller runs git, since what a failure means is the caller's to say.
//

import Foundation

extension GitReader {
    /// A submodule, as its repository's index has it.
    struct Submodule: Hashable {
        /// Its folder, from the one listed.
        let path: String
        /// Whether git looks at it when asked what has changed, and says
        /// what: not when the user marked it `assume-unchanged` or
        /// `skip-worktree`, nor in a merge conflict, where its tag is `M`.
        let isWatched: Bool
    }

    /// The tag `git ls-files -v` starts a watched entry with.
    private static let watchedTag = "H "
    /// How long any such tag is.
    private static let tagLength = 2
    /// What follows the tag in a submodule's entry: its mode.
    private static let submoduleMode = "160000 "
    /// What starts the line of `git worktree list --porcelain` that gives a
    /// worktree's path.
    private static let worktreeLabel = "worktree "

    /// The submodules, checked out or not, of the folder that `git` runs
    /// its arguments in, but for those at `ignored` and SwiftStats' own
    /// folder; by path.
    static func submodules<Failure: Error>(
        ignoring ignored: [String],
        running git: ([String]) throws(Failure) -> Data
    ) throws(Failure) -> [Submodule] {
        let listing = ["--no-optional-locks", "ls-files", "-z", "--stage", "-v"] + trackedPathspecs(ignoring: ignored)
        let mode = Data(submoduleMode.utf8)
        // One in a merge conflict has an entry for each side.
        let submodules = Set(try git(listing).split(separator: 0).compactMap { entry in
            entry.dropFirst(tagLength).starts(with: mode) ? text(of: entry).flatMap(submodule(entry:)) : nil
        })
        return submodules.sorted { $0.path < $1.path }
    }

    /// The submodule `entry` lists (`H 160000 <commit> <stage>`, a tab and
    /// its path); nil when it is the folder listed itself.
    private static func submodule(entry: String) -> Submodule? {
        entry.split(separator: "\t", maxSplits: 1).last.flatMap { folder(String($0)) }.map { path in
            Submodule(path: path, isWatched: entry.hasPrefix(watchedTag))
        }
    }

    /// The nested repositories among `untracked`, the untracked files of
    /// the folder at `root`, which `git` runs its arguments in, by path.
    /// Not the repository's own worktrees, whole copies of it that no
    /// package of it is built with, nor the ones in a folder SwiftMutator
    /// never lists, such as the packages SwiftPM or Xcode fetched, or in
    /// SwiftStats' own.
    static func nestedRepositories<Failure: Error>(
        among untracked: [String],
        in root: URL,
        running git: ([String]) throws(Failure) -> Data
    ) throws(Failure) -> [String] {
        let folders = untracked.filter { $0.hasSuffix("/") }.compactMap(folder).filter { path in
            MutationWorkCopy.isCopied(path, of: root)
        }
        guard folders.isEmpty == false else {
            return []
        }
        let lines = try git(["worktree", "list", "--porcelain", "-z"]).split(separator: 0).compactMap(text(of:))
        let worktrees = Set(lines.filter { $0.hasPrefix(worktreeLabel) }.map { line in
            URL(fileURLWithPath: String(line.dropFirst(worktreeLabel.count))).resolvingSymlinksInPath().path
        })
        return folders.sorted().filter { path in
            worktrees.contains(root.appendingPathComponent(path).resolvingSymlinksInPath().path) == false
        }
    }

    /// The folder git lists as `path`, without the slash it can end in;
    /// nil when that is the folder listed itself.
    private static func folder(_ path: String) -> String? {
        let folder = path.hasSuffix("/") ? String(path.dropLast()) : path
        return folder.isEmpty || folder == "." ? nil : folder
    }
}
