//
//  MutationWorkCopy+Checkouts.swift
//  SwiftStatsCore
//
//  The checkouts inside the repository that git doesn't carry into the
//  mutation collector's copy (issue 63): its submodules, which the clone's
//  checkout leaves as empty folders, and its untracked nested
//  repositories, which git lists as one path. Each is copied from the work
//  tree as it is on disk, uncommitted edits and the files it ignores
//  itself included, so a `.package(path:)` to one builds in the copy as it
//  does in place. Reading the files needs no network and writes nothing in
//  the source, which `git submodule update` would do both of. Its `.git`
//  stays behind, as do the folders SwiftMutator never lists and
//  SwiftStats' own, at any depth, so nested submodules come with it. A
//  submodule that isn't checked out stays an empty folder. The copy's git
//  still knows a submodule by its commit alone, so it lists none of its
//  files as changed; a nested repository's are untracked files there. Left
//  out are a nested repository its repository ignores, as SwiftMutator
//  leaves it out, and the repository's own linked worktrees, whole copies
//  of it that no package of it is built with. A file or folder of a
//  checkout that can't be read is left out too: the package may not use the
//  checkout at all, and a build that needs the file fails and names it.
//

import Foundation

extension MutationWorkCopy {
    /// Copies into `clone`, a checkout of the repository at `top` with its
    /// changes laid over it, the files of each checkout inside that
    /// repository, but for the ones at `ignored`, paths relative to the
    /// package at `packagePath`, and the ones that can't be read: those, by
    /// their paths from `top`.
    static func copyCheckouts(
        of top: URL,
        packagePath: String,
        ignoring ignored: [String],
        into clone: URL
    ) throws(MutationFailure) -> [String] {
        let excluded = Set(GitReader.companions(of: ignored).map { file in
            packagePath.isEmpty ? file : packagePath + "/" + file
        })
        var unread: [String] = []
        for path in try checkouts(in: top) {
            let source = top.appendingPathComponent(path)
            let destination = clone.appendingPathComponent(path)
            guard FileClone.isReadable(source) else {
                unread.append(path + "/")
                continue
            }
            try attempt(path) {
                try FileClone.remove(destination)
                try copyFiles(of: source, to: destination) { file in
                    let isOurs = file.split(separator: "/").last.map(String.init) == StoreLocation.directoryName
                    guard isOurs == false, excluded.contains(path + "/" + file) == false else {
                        return true
                    }
                    let found = source.appendingPathComponent(file)
                    guard isPruned(file) || FileClone.isReadable(found) else {
                        unread.append(path + "/" + file + (FileClone.isDirectory(found) ? "/" : ""))
                        return true
                    }
                    return false
                }
            }
        }
        return unread
    }

    /// The folders of the repository at `top` that are checkouts of their
    /// own: its submodules, checked out or not, and its untracked nested
    /// repositories, but for its own worktrees and the ones in a folder
    /// SwiftMutator never lists, such as SwiftPM's in `.build`, or in
    /// SwiftStats' own; sorted. Git is asked of `top` alone: what is inside
    /// a checkout comes with its files.
    static func checkouts(in top: URL) throws(MutationFailure) -> [String] {
        let run = { (arguments: [String]) throws(MutationFailure) -> Data in
            try git(
                arguments.first { $0.hasPrefix("-") == false } ?? "",
                arguments,
                in: top,
                redacting: [(top, "<repository>")],
                isolated: false
            )
        }
        let submodules = try GitReader.submodules(ignoring: [], running: run).map(\.path).filter { path in
            isCopied(path, of: top)
        }
        let listing = ["--no-optional-locks", "ls-files", "-z", "--others", "--exclude-standard"]
        let untracked = try run(listing + GitReader.pathspecs(ignoring: []))
            .split(separator: 0)
            .compactMap(GitReader.text(of:))
        return try (submodules + GitReader.nestedRepositories(among: untracked, in: top, running: run)).sorted()
    }

    /// Whether the checkout listed at `path` of the repository at `top` is
    /// one the copy takes: a folder, and not in one SwiftMutator never
    /// lists or in SwiftStats' own.
    static func isCopied(_ path: String, of top: URL) -> Bool {
        FileClone.isDirectory(top.appendingPathComponent(path)) && isPruned(path) == false
            && path.split(separator: "/").contains { $0 == StoreLocation.directoryName } == false
    }
}
