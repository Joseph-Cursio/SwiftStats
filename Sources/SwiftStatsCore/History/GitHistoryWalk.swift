//
//  GitHistoryWalk.swift
//  SwiftStatsCore
//
//  The commits behind a package (PRD §7.13): one `git log` over the package
//  directory, newest first in topological order, merges left out (their
//  changes are in the merged commits), each with the files it changed.
//  Every setting that could change git's output is pinned on the command
//  line, so a user's git configuration can't change the history.
//

import Foundation

/// Reads a package's commits.
enum GitHistoryWalk {
    /// The parts of an `ls-tree` entry before its tab: mode, type and blob.
    private static let treeEntryPartCount = 3
    /// Pairs renames among this many files at most; fixed so every machine
    /// pairs the same way.
    private static let renameLimit = 100_000

    /// The commits reachable from `commit` that changed the package at
    /// `packagePath` (from the repository's top level `top`), newest first.
    static func commits(top: URL, commit: String, packagePath: String) throws -> [HistoryCommit] {
        let arguments = [
            "--no-optional-locks", "-c", "core.quotepath=off", "-c", "diff.renames=true",
            "log", commit, "--no-merges", "--topo-order", "--root", "--no-relative", "--raw", "-M",
            "-l\(renameLimit)", "--no-abbrev", "-z", "--no-show-signature", "--no-color", "--no-mailmap",
            "--no-ext-diff", "--no-textconv",
            "--format=\(GitLogReader.format)",
            "--", packagePath.isEmpty ? "." : packagePath
        ]
        let data = try ProcessRunner.run(executable: GitReader.git, arguments: arguments, in: top)
        return try GitLogReader.commits(in: data, packagePath: packagePath)
    }

    /// The Swift files `commit` holds that uncommitted changes removed from
    /// the package at `root`, relative to it: the ones that committing every
    /// change to a tracked file would remove. A moved file's old path is
    /// one, staged or not; a file a sparse checkout leaves out isn't. Git
    /// may run a changed file's filters, so only Swift files are asked for:
    /// a missing `git-lfs` or a broken submodule has no say here.
    static func removedFiles(from root: URL, since commit: String) throws -> Set<String> {
        let arguments = [
            "--no-optional-locks", "-c", "core.quotepath=off", "diff", "--name-only", "-z", "--no-renames",
            "--diff-filter=D", "--no-ext-diff", "--no-color", "--ignore-submodules=all", "--relative", commit,
            "--", "*.swift"
        ]
        let data = try ProcessRunner.run(executable: GitReader.git, arguments: arguments, in: root)
        return Set(data.split(separator: 0).compactMap(GitReader.text(of:)))
    }

    /// The files of the package at `commit`, with their blobs, relative to
    /// the package root; none when the commit doesn't hold the package's
    /// directory yet, whose code is then all uncommitted.
    static func files(top: URL, commit: String, packagePath: String) throws -> [String: String] {
        let tree = packagePath.isEmpty ? commit : "\(commit):\(packagePath)"
        guard packagePath.isEmpty || GitReader.output(["cat-file", "-e", tree], in: top) != nil else {
            return [:]
        }
        let data = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: ["--no-optional-locks", "-c", "core.quotepath=off", "ls-tree", "-r", "-z", "--full-tree", tree],
            in: top
        )
        var files: [String: String] = [:]
        let listing = String(bytes: data, encoding: .utf8) ?? ""
        for entry in listing.split(separator: "\u{0}") {
            // `<mode> blob <hash>\t<path>`
            guard let tab = entry.firstIndex(of: "\t") else {
                continue
            }
            let head = entry[..<tab].split(separator: " ")
            guard head.count == treeEntryPartCount, head[1] == "blob", let blob = head.last else {
                continue
            }
            files[String(entry[entry.index(after: tab)...])] = String(blob)
        }
        return files
    }
}
