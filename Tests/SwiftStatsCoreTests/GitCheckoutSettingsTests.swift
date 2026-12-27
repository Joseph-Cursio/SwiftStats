import Foundation
@testable import SwiftStatsCore
import Testing

/// The git state of a package with a submodule that git's settings, or its
/// own index, keep git from looking into (PRD §6.2, issue 63): what changed
/// there counts all the same, and reading it starts nothing.
@Suite("Git checkout settings")
struct GitCheckoutSettingsTests {
    /// The submodule's folder.
    private static let folder = "Vendor/Core"
    /// Its source file, from the package's root.
    private static let core = "Vendor/Core/Core.swift"

    /// A package with a submodule holding `Core.swift`, committed.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        try NestedCheckouts.addSubmodule(
            at: folder,
            of: repository.root,
            holding: ["Core.swift": WorkCopyHarness.swift],
            in: repository
        )
        try repository.commit("one", day: 0)
        return repository
    }

    @Test(
        "a new file in a submodule is a change when the settings hide new files, the package's or the submodule's",
        arguments: ["", folder]
    )
    func hiddenNewFiles(settingsOf path: String) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let configured = repository.root.appendingPathComponent(path)
        try SnapshotHarness.runGit(["config", "status.showUntrackedFiles", "no"], in: configured)
        let clean = GitReader.read(packageRoot: repository.root)
        try repository.write(["\(Self.folder)/New.swift": ""])

        #expect(clean.isDirty == false)
        #expect(GitReader.read(packageRoot: repository.root).isDirty)
    }

    @Test("a submodule's own submodule counts when no .gitmodules names it and the settings ignore submodules")
    func unnamedSubmodule() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try NestedCheckouts.nest(["Leaf.swift": WorkCopyHarness.swift], at: "Leaf", in: submodule)
        try SnapshotHarness.runGit(["add", "Leaf"], in: submodule)
        try SnapshotHarness.runGit(["commit", "-q", "-m", "two"], in: submodule)
        try SnapshotHarness.runGit(["config", "diff.ignoreSubmodules", "all"], in: submodule)
        try repository.commit("two", day: 1)
        let clean = GitReader.read(packageRoot: repository.root)
        try repository.write(["\(Self.folder)/Leaf/Leaf.swift": WorkCopyHarness.changed])

        #expect(clean.isDirty == false)
        #expect(GitReader.read(packageRoot: repository.root).isDirty)
        #expect(try GitReader.changedSubmodules(in: repository.root) == [Self.folder])
    }

    @Test("an edit in a submodule in a merge conflict is a change of its own")
    func conflict() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        var trees = [try repository.git(["write-tree"])]
        for digit in ["1", "2"] {
            let commit = String(repeating: digit, count: 40)
            try repository.git(["update-index", "--cacheinfo", "160000,\(commit),\(Self.folder)"])
            trees.append(try repository.git(["write-tree"]))
        }
        // The base, ours, which the index holds, and theirs.
        try repository.git(["read-tree", "-m", trees[0], trees[2], trees[1]])
        let entries = try repository.git(["ls-files", "--unmerged"])

        let before = GitReader.read(packageRoot: repository.root)
        let named = try GitReader.changedSubmodules(in: repository.root)
        try repository.write([Self.core: WorkCopyHarness.changed])
        let edited = GitReader.read(packageRoot: repository.root)

        #expect(entries.split(separator: "\n").count == 3)
        #expect(edited.isDirty && edited != before)
        #expect(named.isEmpty)
        #expect(try GitReader.changedSubmodules(in: repository.root) == [Self.folder])
    }

    @Test("reading doesn't start the file system monitor that a checkout's settings ask for")
    func monitor() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let side = repository.root.appendingPathComponent("Side")
        try NestedCheckouts.nest(["A.swift": WorkCopyHarness.swift], at: "Side", in: repository.root)
        let started = repository.root.appendingPathComponent(".git/started")
        let monitor = repository.root.appendingPathComponent(".git/monitor")
        try Data("#!/bin/sh\ntouch '\(started.path)'\n".utf8).write(to: monitor)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: monitor.path)
        let checkouts = [repository.root.appendingPathComponent(Self.folder), side]
        for checkout in checkouts {
            try SnapshotHarness.runGit(["config", "core.fsmonitor", monitor.path], in: checkout)
        }

        try repository.write(["\(Self.folder)/New.swift": ""])
        let state = GitReader.read(packageRoot: repository.root)
        let isStarted = FileClone.exists(started)

        #expect(state.isDirty)
        #expect(isStarted == false)
        // git by itself does start it.
        for checkout in checkouts {
            try? FileManager.default.removeItem(at: started)
            try SnapshotHarness.runGit(["status"], in: checkout)
            #expect(FileClone.exists(started), "\(checkout.lastPathComponent)")
        }
    }
}
