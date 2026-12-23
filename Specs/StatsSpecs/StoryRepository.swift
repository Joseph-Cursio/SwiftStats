import Foundation
@testable import SwiftStatsCore

/// A scenario's package as a git repository in a temporary folder, with a
/// folder beside it for the stand-ins of the tools a scan runs. Each commit
/// is a day after the one before, the first on 2026-01-01.
struct StoryRepository {
    /// 2026-01-01T00:00:00Z.
    private static let firstDay = 1_767_225_600

    /// The repository's folder, which the package is at the top of.
    let root: URL
    /// The folder of the stand-ins.
    let tools: URL

    /// A new, empty repository.
    init() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        root = folder.appendingPathComponent("package")
        tools = folder.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        try Data("// swift-tools-version: 6.0\n".utf8).write(to: root.appendingPathComponent("Package.swift"))
        try git(["init", "-q", "-b", "main"], day: 0)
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
        for (path, text) in version.files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(text.utf8).write(to: url)
        }
        try git(["add", "-A"], day: day)
        try git(["commit", "-q", "-m", version.subject], day: day)
    }

    /// Removes the repository and the stand-ins.
    func remove() {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }

    /// Runs git in the repository, on day `day`.
    private func git(_ arguments: [String], day: Int) throws {
        let date = "@\(Self.firstDay + day * HistoryCollector.day) +0000"
        _ = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: [
                "-c", "user.name=Specs", "-c", "user.email=specs@example.invalid", "-c", "commit.gpgsign=false"
            ] + arguments,
            in: root,
            environment: ["GIT_AUTHOR_DATE": date, "GIT_COMMITTER_DATE": date]
        )
    }
}
