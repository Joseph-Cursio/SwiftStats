//
//  GitHistoryWalk.swift
//  SwiftStatsCore
//
//  The commits behind a package (PRD §7.13): one `git log` over the package
//  directory, newest first in topological order, merges left out (their
//  changes are in the merged commits), each with the files it changed.
//  Every setting that could change git's output is pinned on the command
//  line, so a user's git configuration can't change the history, and
//  `GitReader` runs git without the variables that change what a pathspec
//  names.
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
            "log", commit, "--no-merges", "--topo-order", "--no-follow", "--root", "--no-relative", "--raw", "-M",
            "-l\(renameLimit)", "--no-abbrev", "-z", "--no-show-signature", "--no-color", "--no-mailmap",
            "--no-ext-diff", "--no-textconv", GitReader.pathOrder, GitReader.utf8Messages,
            "--format=\(GitLogReader.format)",
            "--", packagePath.isEmpty ? "." : packagePath
        ]
        let data = try GitReader.run(arguments, in: top)
        return try GitLogReader.commits(in: data, packagePath: packagePath)
    }

    /// The Swift files `commit` holds that uncommitted changes removed from
    /// the package at `root`, relative to it: the ones that committing every
    /// change to a tracked file would remove. A moved file's old path is
    /// one, staged or not; a file a sparse checkout leaves out isn't. Nor is
    /// a name that isn't UTF-8 when the file it reads as is there. Git
    /// may run a changed file's filters, so only Swift files are asked for:
    /// a missing `git-lfs` or a broken submodule has no say here.
    static func removedFiles(from root: URL, since commit: String) throws -> Set<String> {
        let arguments = [
            "--no-optional-locks", "-c", "core.quotepath=off", "diff", "--name-only", "-z", "--no-renames",
            "--diff-filter=D", "--no-ext-diff", "--no-color", "--ignore-submodules=all", GitReader.pathOrder,
            "--relative", commit, "--", "*.swift"
        ]
        let data = try GitReader.run(arguments, in: root)
        let names = data.split(separator: 0).compactMap { name -> String? in
            let path = GitReader.anyText(of: name)
            let isThere = GitReader.text(of: name) == nil
                && FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
            return isThere ? nil : path
        }
        return Set(names)
    }

    /// The files of the package at `commit`, with their blobs, relative to
    /// the package root; none when the commit doesn't hold the package's
    /// directory yet, whose code is then all uncommitted. A name that isn't
    /// UTF-8 is read as Latin-1, as the commits' names are, unless another
    /// file has the name that gives.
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
        for entry in data.split(separator: 0) {
            // `<mode> blob <hash>\t<path>`
            guard let tab = entry.firstIndex(of: UInt8(ascii: "\t")) else {
                continue
            }
            let head = GitReader.anyText(of: entry[..<tab]).split(separator: " ")
            guard head.count == treeEntryPartCount, head[1] == "blob", let blob = head.last else {
                continue
            }
            let name = entry[entry.index(after: tab)...]
            let path = GitReader.anyText(of: name)
            if files[path] == nil || GitReader.text(of: name) != nil {
                files[path] = String(blob)
            }
        }
        return files
    }
}
