import Foundation
@testable import SwiftStatsCore
import Testing

/// The checkouts inside a repository in the copy SwiftMutator runs in
/// (issue 63): its submodules and untracked nested repositories, which git
/// carries into no clone, come from the work tree as they are on disk, so
/// a package finds the local dependency it keeps in one.
@Suite("Mutation work copy checkouts")
struct MutationWorkCopyCheckoutTests {
    /// The package's own source file.
    private static let library = "Sources/Lib/A.swift"
    /// A submodule's.
    private static let core = "Sources/Core/Core.swift"
    /// A manifest.
    private static let manifest = "// swift-tools-version: 6.0\n"

    @Test("""
        a submodule is in the copy as it is on disk: uncommitted, untracked and ignored files, a submodule of its \
        own, no .git entry and no build; one that isn't checked out stays empty, and the source keeps every byte
        """)
    func submodules() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([Self.library: WorkCopyHarness.swift])
        let files = [
            "Package.swift": Self.manifest, ".gitignore": "*.gen\n", Self.core: WorkCopyHarness.swift, "Gone.txt": ""
        ]
        for folder in ["Vendor/Core", "Vendor/Unused"] {
            try NestedCheckouts.addSubmodule(at: folder, of: repository.root, holding: files, in: repository)
        }
        try repository.commit("one", day: 0)
        try repository.git(["submodule", "--quiet", "deinit", "-f", "Vendor/Unused"])
        let submodule = repository.root.appendingPathComponent("Vendor/Core")
        try NestedCheckouts.addSubmodule(at: "Deps/Leaf", of: submodule, holding: files, in: repository)
        try NestedCheckouts.write([
            Self.core: WorkCopyHarness.changed,
            "Sources/Core/New.swift": WorkCopyHarness.swift,
            "data.gen": "generated\n",
            ".build/debug/Gen.swift": WorkCopyHarness.swift,
            ".swiftstats/stats.sqlite": "db"
        ], in: submodule)
        try FileManager.default.removeItem(at: submodule.appendingPathComponent("Gone.txt"))
        #expect(mkfifo(submodule.appendingPathComponent("pipe").path, 0o600) == 0)
        _ = try repository.git(["status", "--porcelain"])
        let before = NestedCheckouts.state(of: repository.root)

        let (_, copy) = try WorkCopyHarness.copy(repository.root, scanning: [Self.library], ignoring: [])

        #expect(WorkCopyHarness.entries(of: copy.project) == [
            ".gitmodules", "Package.swift", Self.library, "Vendor/Core/.gitignore", "Vendor/Core/.gitmodules",
            "Vendor/Core/Deps/Leaf/.gitignore", "Vendor/Core/Deps/Leaf/Gone.txt",
            "Vendor/Core/Deps/Leaf/Package.swift", "Vendor/Core/Deps/Leaf/\(Self.core)", "Vendor/Core/Package.swift",
            "Vendor/Core/\(Self.core)", "Vendor/Core/Sources/Core/New.swift", "Vendor/Core/data.gen"
        ])
        #expect(try WorkCopyHarness.text("Vendor/Core/\(Self.core)", in: copy.project) == WorkCopyHarness.changed)
        #expect(FileClone.exists(copy.project.appendingPathComponent("Vendor/Core/.git")) == false)
        #expect(FileClone.exists(copy.project.appendingPathComponent("Vendor/Core/Deps/Leaf/.git")) == false)
        #expect(FileClone.isDirectory(copy.project.appendingPathComponent("Vendor/Unused")))
        #expect(copy.fixedFiles == 0)
        // The copy's git lists nothing of a submodule as changed, so a
        // --since run doesn't choose its files.
        let status = try repository.git(["-C", copy.project.path, "status", "--porcelain"])
        #expect(status.isEmpty)
        #expect(NestedCheckouts.state(of: repository.root) == before)
    }

    @Test("""
        a package below the top level finds a submodule elsewhere in its repository, and a store kept in one is \
        left out
        """)
    func outsideThePackage() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            "Packages/App/Package.swift": Self.manifest, "Packages/App/\(Self.library)": WorkCopyHarness.swift
        ])
        for path in ["Vendor/Core", "Packages/App/Data"] {
            try NestedCheckouts.addSubmodule(
                at: path,
                of: repository.root,
                holding: [Self.core: WorkCopyHarness.swift],
                in: repository
            )
        }
        try repository.commit("one", day: 0)
        try repository.write(["Packages/App/Data/stats.sqlite": "db", "Packages/App/Data/stats.sqlite-wal": "wal"])

        let (_, copy) = try WorkCopyHarness.copy(
            repository.root.appendingPathComponent("Packages/App"),
            scanning: [Self.library],
            ignoring: ["Data/stats.sqlite"]
        )

        let clone = copy.work.appendingPathComponent(repository.root.lastPathComponent)
        #expect(WorkCopyHarness.entries(of: clone) == [
            ".gitmodules", "Package.swift", "Packages/App/Data/\(Self.core)", "Packages/App/Package.swift",
            "Packages/App/\(Self.library)", "Vendor/Core/\(Self.core)"
        ])
    }

    @Test("""
        an untracked nested repository is in the copy as it is on disk, but not one git ignores, one in a build \
        folder, or a worktree of the repository itself
        """)
    func nestedRepositories() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([".gitignore": "Ignored/\n", Self.library: WorkCopyHarness.swift])
        try repository.commit("one", day: 0)
        try repository.git(["worktree", "add", "-q", "Trees/other"])
        for path in ["Local/Side", "Ignored/Side", ".build/checkouts/Side"] {
            try NestedCheckouts.nest([Self.core: WorkCopyHarness.swift], at: path, in: repository.root)
        }
        try repository.write(["Local/Side/\(Self.core)": WorkCopyHarness.changed])

        let checkouts = try MutationWorkCopy.checkouts(in: repository.root)
        let (_, copy) = try WorkCopyHarness.copy(repository.root, scanning: [Self.library], ignoring: [])

        #expect(checkouts == ["Local/Side"])
        // SwiftMutator lists no Swift file of an ignored checkout.
        #expect(WorkCopyHarness.entries(of: copy.project) == [
            ".gitignore", "Local/Side/\(Self.core)", "Package.swift", Self.library
        ])
        #expect(try WorkCopyHarness.text("Local/Side/\(Self.core)", in: copy.project) == WorkCopyHarness.changed)
        #expect(FileClone.exists(copy.project.appendingPathComponent("Local/Side/.git")) == false)
    }

    @Test("a file or folder of a checkout that can't be read is left out of the copy, which says so")
    func unreadable() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([Self.library: WorkCopyHarness.swift])
        try repository.commit("one", day: 0)
        let closed = ["Local/Side/Closed/", "Local/Side/closed.txt"]
        try NestedCheckouts.nest(
            [Self.core: WorkCopyHarness.swift, "Closed/a.txt": "", "closed.txt": ""],
            at: "Local/Side",
            in: repository.root
        )
        let links = repository.root.appendingPathComponent("Local/Side/link").path
        try FileManager.default.createSymbolicLink(atPath: links, withDestinationPath: "nowhere")
        for path in closed {
            chmod(repository.root.appendingPathComponent(path).path, 0)
        }
        defer { chmod(repository.root.appendingPathComponent(closed[0]).path, 0o700) }

        let (_, copy) = try WorkCopyHarness.copy(repository.root, scanning: [Self.library], ignoring: [])

        #expect(WorkCopyHarness.entries(of: copy.project) == [
            "Local/Side/\(Self.core)", "Local/Side/link", "Package.swift", Self.library
        ])
        #expect(copy.unread == closed)
    }

    @Test("a scanned file in a submodule is checked against the scan's hash, after the submodule is copied")
    func hashCheckedLast() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try NestedCheckouts.addSubmodule(
            at: "Vendor/Core",
            of: repository.root,
            holding: [Self.core: WorkCopyHarness.swift],
            in: repository
        )
        try repository.commit("one", day: 0)
        let path = "Vendor/Core/\(Self.core)"
        let scanned = try WorkCopyHarness.scanned([path], in: repository.root)
        let git = GitReader.read(packageRoot: repository.root)

        let (directory, copy) = try WorkCopyHarness.copy(repository.root, scanning: [path], ignoring: [])
        try copy.finish(in: directory)
        try repository.write([path: WorkCopyHarness.changed])

        // Nothing for the check to put right.
        #expect(copy.fixedFiles == 0)

        #expect(throws: MutationFailure(description: "\(path) changed after the scan read it; scan again")) {
            try MutationWorkCopy.make(
                packageRoot: repository.root,
                git: git,
                scanned: scanned,
                ignoring: [],
                in: directory
            )
        }
        #expect(FileClone.exists(directory.work) == false)
    }
}
