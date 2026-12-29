import Foundation
@testable import SwiftStatsCore

/// A scenario's package as a git repository in a temporary folder, with a
/// folder beside it for the stand-ins of the tools a scan runs. Each commit
/// is a day after the one before, the first on 2026-01-01.
struct StoryRepository {
    /// 2026-01-01T00:00:00Z.
    private static let firstDay = 1_767_225_600

    /// The temporary folder that holds the repository and the stand-ins.
    let folder: URL
    /// The repository's folder, which the package is at the top of.
    let root: URL
    /// The folder of the stand-ins.
    let tools: URL

    /// A new, empty repository.
    init() throws {
        try self.init(folder: "package")
    }

    /// A new, empty repository at `path` in the temporary folder.
    init(folder path: String) throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        root = folder.appendingPathComponent(path)
        tools = folder.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        try Data("// swift-tools-version: 6.0\n".utf8).write(to: root.appendingPathComponent("Package.swift"))
        try git(["init", "-q", "-b", "main"], day: 0)
        // What the user's own git ignores everywhere, `.build` perhaps.
        try set("core.excludesFile", to: "/dev/null")
    }

    /// Writes the stand-in `name`, a shell script holding `body`; its file.
    func writeTool(_ name: String, _ body: String) throws -> URL {
        let executable = tools.appendingPathComponent(name)
        try body.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        return executable
    }

    /// Makes the package's files `version`'s, and commits them on day `day`.
    func commit(_ version: CloneStory.Version, day: Int) throws {
        try write(version.files, in: root)
        try git(["add", "-A"], day: day)
        try git(["commit", "-q", "-m", version.subject], day: day)
    }

    /// Commits every file of the repository on day `day`.
    func commitAll(day: Int) throws {
        try git(["add", "-A"], day: day)
        try git(["commit", "-q", "-m", "Day \(day)"], day: day)
    }

    /// Makes the file at `path` hold `text`, and commits it on day `day`
    /// with `message` as its bytes are, which `git commit` would turn into
    /// UTF-8.
    func commit(_ text: String, at path: String, message: Data, day: Int) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try git(["add", "-A"], day: day)
        try commitStaged(message: message, day: day)
    }

    /// Commits a file of one line at `path` on day `day`. Its bytes needn't
    /// be UTF-8, so it is never written to disk, where macOS allows no such
    /// name.
    func commitFile(at path: Data, day: Int) throws {
        try stage("A line.\n", at: path, day: day)
        try commitStaged(message: Data("Add a file".utf8), day: day)
    }

    /// Makes the file at `path` hold `text` in git's index alone, so the
    /// working tree stays as it was.
    func stage(_ text: String, at path: Data, day: Int) throws {
        let entry = tools.appendingPathComponent("entry")
        try Data(text.utf8).write(to: entry)
        let blob = try git(["hash-object", "-w", entry.path], day: day)
        try (Data("100644 \(blob)\t".utf8) + path + [0]).write(to: entry)
        _ = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: ["update-index", "-z", "--index-info"],
            in: root,
            input: entry
        )
    }

    /// Writes `files`, by their paths from `folder`.
    func write(_ files: [String: String], in folder: URL) throws {
        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(text.utf8).write(to: url)
        }
    }

    /// Makes `folder` a repository of its own, holding `files` at its one
    /// commit.
    func nest(_ files: [String: String], at folder: URL) throws {
        try write(files, in: folder)
        for arguments in [["init", "-q", "-b", "main"], ["add", "-A"], ["commit", "-q", "-m", "First"]] {
            try git(["-C", folder.path] + arguments, day: 0)
        }
    }

    /// Writes `files` in the repository at `folder`, inside this one, and
    /// commits them there on day `day`.
    func commit(_ files: [String: String], at folder: URL, day: Int) throws {
        try write(files, in: folder)
        try git(["-C", folder.path, "add", "-A"], day: day)
        try git(["-C", folder.path, "commit", "-q", "-m", "Later"], day: day)
    }

    /// Adds a submodule at `path`, holding `files`, for the next commit. The
    /// repository it comes from is beside the stand-ins.
    func addSubmodule(at path: String, holding files: [String: String]) throws {
        let origin = tools.appendingPathComponent("origins/\(UUID().uuidString)")
        try nest(files, at: origin)
        try git(["-c", "protocol.file.allow=always", "submodule", "--quiet", "add", origin.path, path], day: 0)
    }

    /// Makes the branch `name` from the current commit, for the next ones.
    func start(_ name: String, day: Int) throws {
        try git(["checkout", "-q", "-b", name], day: day)
    }

    /// Goes on with the branch `name`, made from the current commit when
    /// there is none.
    func checkOut(_ name: String) throws {
        let isThere = (try? git(["rev-parse", "--verify", "--quiet", "refs/heads/\(name)"], day: 0)) != nil
        try git(["checkout", "-q"] + (isThere ? [] : ["-b"]) + [name], day: 0)
    }

    /// Whether every file is committed as it is.
    func isClean() throws -> Bool {
        try git(["status", "--porcelain"], day: 0).isEmpty
    }

    /// Merges the branch `name` into the main line on day `day`, with git's
    /// own message.
    func merge(_ name: String, day: Int) throws {
        try git(["checkout", "-q", "main"], day: day)
        try git(["merge", "-q", "--no-ff", "--no-edit", name], day: day)
    }

    /// Commits what is staged on day `day`, with `message`.
    private func commitStaged(message: Data, day: Int) throws {
        let tree = try git(["write-tree"], day: day)
        let parent = (try? git(["rev-parse", "--verify", "--quiet", "HEAD"], day: day)).map { "parent \($0)\n" } ?? ""
        let person = "Specs <specs@example.invalid> \(Self.firstDay + day * HistoryCollector.day) +0000"
        let head = "tree \(tree)\n\(parent)author \(person)\ncommitter \(person)\n\n"
        let object = tools.appendingPathComponent("commit")
        try (Data(head.utf8) + message + Data("\n".utf8)).write(to: object)
        let hash = try git(["hash-object", "-t", "commit", "-w", object.path], day: day)
        try git(["update-ref", "HEAD", hash], day: day)
    }

    /// Every commit, oldest first.
    func commits() throws -> [String] {
        try git(["rev-list", "--reverse", "HEAD"], day: 0).split(separator: "\n").map(String.init)
    }

    /// Sets the repository's git setting `name` to `value`.
    func set(_ name: String, to value: String) throws {
        try git(["config", name, value], day: 0)
    }

    /// Removes the repository, locked files too, and the stand-ins.
    func remove() {
        try? FileClone.remove(folder)
    }

    /// Runs git in the repository, on day `day`, and gives what it prints.
    @discardableResult
    private func git(_ arguments: [String], day: Int) throws -> String {
        let date = "@\(Self.firstDay + day * HistoryCollector.day) +0000"
        let output = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: [
                "-c", "user.name=Specs", "-c", "user.email=specs@example.invalid", "-c", "commit.gpgsign=false"
            ] + arguments,
            in: root,
            // Without the user's own settings, which may name hooks to run.
            environment: ["GIT_AUTHOR_DATE": date, "GIT_COMMITTER_DATE": date, "GIT_CONFIG_GLOBAL": "/dev/null"]
        )
        return (String(bytes: output, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
