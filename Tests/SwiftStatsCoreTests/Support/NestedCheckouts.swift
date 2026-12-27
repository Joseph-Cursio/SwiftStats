import Foundation
@testable import SwiftStatsCore

/// Repositories inside a `HistoryRepository`, submodules and untracked
/// ones, and what the tests read back of the source, which a copy must
/// leave as it was.
enum NestedCheckouts {
    /// Adds a submodule at `path` of the checkout at `root`, in or at the
    /// top of `repository`, holding `files` at its one commit. The
    /// repository it is cloned from is kept in `repository`'s `.git`.
    static func addSubmodule(
        at path: String,
        of root: URL,
        holding files: [String: String],
        in repository: HistoryRepository
    ) throws {
        let origins = repository.root.appendingPathComponent(".git/origins")
        try addSubmodule(at: path, of: root, holding: files, keptIn: origins)
    }

    /// Adds a submodule at `path` of the checkout at `root`, holding
    /// `files` at its one commit. The repository it is cloned from is kept
    /// in the folder `origins`.
    static func addSubmodule(
        at path: String,
        of root: URL,
        holding files: [String: String],
        keptIn origins: URL
    ) throws {
        let origin = origins.appendingPathComponent(UUID().uuidString)
        try write(files, in: origin)
        try commitAll(in: origin)
        try SnapshotHarness.runGit(
            ["-c", "protocol.file.allow=always", "submodule", "--quiet", "add", origin.path, path],
            in: root
        )
    }

    /// Makes the folder at `path` below `root` a repository of its own,
    /// with `files` at its one commit.
    static func nest(_ files: [String: String], at path: String, in root: URL) throws {
        let folder = root.appendingPathComponent(path)
        try write(files, in: folder)
        try commitAll(in: folder)
    }

    /// Writes `files`, by their paths from `folder`.
    static func write(_ files: [String: String], in folder: URL) throws {
        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Every file below `root` but SwiftStats' own, git's among them, with
    /// the hash of its bytes and the date it was last changed.
    static func state(of root: URL) -> [String: String] {
        var state: [String: String] = [:]
        let files = FileManager.default.enumerator(atPath: root.path)
        while let path = files?.nextObject() as? String {
            if path == StoreLocation.directoryName {
                files?.skipDescendants()
                continue
            }
            let date = files?.fileAttributes?[.modificationDate] as? Date
            let hash = ContentHash.sha256(ofFileAt: root.appendingPathComponent(path)) ?? "none"
            state[path] = "\(hash) \(date?.timeIntervalSince1970 ?? 0)"
        }
        return state
    }

    /// Makes `folder` a repository and commits everything in it.
    private static func commitAll(in folder: URL) throws {
        for arguments in [["init", "-q", "-b", "main"], ["add", "-A"], ["commit", "-q", "-m", "one"]] {
            _ = try ProcessRunner.run(
                executable: GitReader.git,
                arguments: [
                    "-c", "user.name=SwiftStats Tests", "-c", "user.email=tests@example.invalid",
                    "-c", "commit.gpgsign=false"
                ] + arguments,
                in: folder
            )
        }
    }
}
