//
//  CopyCodeReader.swift
//  SwiftStatsCore
//
//  Reads Swift files as a commit holds them, for the code divergent clones
//  (PRD §8) compares. Files are read with one `git cat-file --batch` and
//  parsed in parallel.
//

import Foundation

/// Reads the code of a commit's files.
enum CopyCodeReader {
    /// A file's versions on each side of a commit, not read yet.
    private struct Sides {
        /// The file before the commit.
        let before: WantedFile?
        /// The file after it.
        let after: WantedFile?
    }

    /// The code of each file of `modules` (its module, by its path from the
    /// package root) at `commit`, in the package at `packagePath` from
    /// `top`, the repository's top level. A file the commit doesn't hold,
    /// or that isn't UTF-8, is left out.
    static func read(
        _ modules: [String: String],
        commit: String,
        packagePath: String,
        top: URL
    ) throws -> [String: FileCode] {
        guard modules.isEmpty == false else {
            return [:]
        }
        let blobs = try GitHistoryWalk.files(top: top, commit: commit, packagePath: packagePath)
        let files = modules.sorted { $0.key < $1.key }.compactMap { path, module in
            blobs[path].map { WantedFile(blob: $0, path: path, module: module, isTest: false) }
        }
        let read = try code(of: files, top: top)
        return Dictionary(zip(files, read).compactMap { file, code in code.map { (file.path, $0) } }) { first, _ in
            first
        }
    }

    /// What each commit of `modules` (by hash, the files to read and their
    /// modules) from `earlier` to `later` did to those files: the two
    /// sides of each change that starts or ends at one of them.
    static func readSteps(
        _ modules: [String: [String: String]],
        from earlier: String,
        to later: String,
        packagePath: String,
        top: URL
    ) throws -> [String: CommitStep] {
        guard modules.isEmpty == false else {
            return [:]
        }
        let commits = try GitHistoryWalk.commits(
            top: top,
            commit: "\(earlier)..\(later)",
            packagePath: packagePath
        )
        var sides: [(hash: String, files: Sides)] = []
        for commit in commits {
            let paths = modules[commit.hash] ?? [:]
            for change in commit.changes {
                if let module = [change.newPath, change.oldPath].compactMap(\.self).compactMap({ paths[$0] }).first {
                    sides.append((commit.hash, Sides(
                        before: version(change.oldPath, blob: change.oldBlob, module: module),
                        after: version(change.newPath, blob: change.newBlob, module: module)
                    )))
                }
            }
        }
        // Each file once, however many commits start or end at it.
        let wanted = sides.flatMap { [$0.files.before, $0.files.after] }.compactMap(\.self)
        let files = Dictionary(grouping: wanted, by: key).sorted { $0.key < $1.key }.map { $0.value[0] }
        let read = zip(files, try code(of: files, top: top)).compactMap { file, code in
            code.map { (key(of: file), $0) }
        }
        let codes = Dictionary(read) { first, _ in first }
        return sides.reduce(into: [:]) { steps, side in
            var step = steps[side.hash] ?? .empty
            if let file = side.files.before {
                step.before[file.path] = codes[key(of: file)]
            }
            if let file = side.files.after {
                step.after[file.path] = codes[key(of: file)]
            }
            steps[side.hash] = step
        }
    }

    /// The file at `path` with the contents `blob`; nil when either is missing.
    private static func version(_ path: String?, blob: String?, module: String) -> WantedFile? {
        guard let path, let blob else {
            return nil
        }
        return WantedFile(blob: blob, path: path, module: module, isTest: false)
    }

    /// What tells `file` from any other version of any file.
    private static func key(of file: WantedFile) -> String {
        [file.blob, file.path, file.module].joined(separator: "\u{0}")
    }

    /// The code of each of `files`, in their order; nil for one that git
    /// can't give or that isn't UTF-8.
    private static func code(of files: [WantedFile], top: URL) throws -> [FileCode?] {
        let contents = try BlobReader.read(Set(files.map(\.blob)).sorted(), top: top)
        return Parallel.map(files) { file in
            contents[file.blob]
                .flatMap { SourceDecoding.parsedFile($0, path: file.path) }
                .map { FileCode($0, module: file.module) }
        }
    }
}
