import Foundation
@testable import SwiftStatsCore
import Testing

/// The git state of a package with checkouts of their own inside it (PRD
/// §6.2, issue 63): what is uncommitted in a submodule or a nested
/// repository is a change of the package's, told apart from any other, so
/// results made with it are neither a commit's nor another tree's.
@Suite("Git checkout state")
struct GitCheckoutStateTests {
    /// The submodule's folder.
    private static let folder = "Vendor/Core"
    /// Its source file, from the package's root.
    private static let core = "Vendor/Core/Core.swift"

    /// A package with a submodule holding `Core.swift` and ignoring
    /// `*.gen`, both committed.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        try NestedCheckouts.addSubmodule(
            at: folder,
            of: repository.root,
            holding: ["Core.swift": WorkCopyHarness.swift, ".gitignore": "*.gen\n"],
            in: repository
        )
        try repository.commit("one", day: 0)
        return repository
    }

    @Test(
        """
        a submodule's edited and new files are changes, each edit another one, whatever the repository's settings \
        ignore; its ignored files, a store kept in it and SwiftPM's build folder aren't
        """,
        arguments: ["none", "untracked", "dirty", "all"]
    )
    func submodule(ignoring setting: String) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.git(["config", "submodule.\(Self.folder).ignore", setting])
        let store = "\(Self.folder)/stats.sqlite"
        let read = { GitReader.read(packageRoot: repository.root, ignoring: [store]) }

        try repository.write([
            "\(Self.folder)/data.gen": "", store: "db", store + "-wal": "wal", "\(Self.folder)/.build/.lock": "1"
        ])
        let clean = read()
        try repository.write(["\(Self.folder)/New.swift": WorkCopyHarness.swift])
        let added = read()
        try repository.write(["\(Self.folder)/New.swift": WorkCopyHarness.changed])
        let addedAnother = read()
        try FileManager.default.removeItem(at: repository.root.appendingPathComponent("\(Self.folder)/New.swift"))
        try repository.write([Self.core: WorkCopyHarness.changed])
        let edited = read()
        try repository.write([Self.core: "let value = 3\n"])
        let editedAgain = read()
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try SnapshotHarness.runGit(["commit", "-q", "-a", "-m", "two"], in: submodule)
        let moved = read()

        #expect(clean.isDirty == false)
        let changed = [added, addedAnother, edited, editedAgain, moved]
        let hashes = Set(changed.compactMap(\.dirtyHash))
        #expect(hashes.count == changed.count)
    }

    @Test("a change in a submodule of a submodule is one too; a submodule that isn't checked out has none")
    func nestedSubmodule() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try NestedCheckouts.addSubmodule(
            at: "Deps/Leaf",
            of: submodule,
            holding: ["Leaf.swift": WorkCopyHarness.swift],
            in: repository
        )
        try SnapshotHarness.runGit(["commit", "-q", "-m", "two"], in: submodule)
        try repository.commit("two", day: 1)
        let clean = GitReader.read(packageRoot: repository.root)
        try NestedCheckouts.write(["Deps/Leaf/New.swift": WorkCopyHarness.swift], in: submodule)
        let added = GitReader.read(packageRoot: repository.root)
        try repository.git(["submodule", "--quiet", "deinit", "-f", "--all"])
        let without = GitReader.read(packageRoot: repository.root)

        #expect(clean.isDirty == false)
        #expect(added.isDirty)
        #expect(without == clean)
    }

    @Test("""
        a submodule counts in a folder a copy for mutations leaves out, in .build too, and when git was told not to \
        look at it, as does one inside a submodule whose settings ignore its changes
        """)
    func overlooked() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let submodule = repository.root.appendingPathComponent(Self.folder)
        let files = ["A.swift": WorkCopyHarness.swift]
        try NestedCheckouts.addSubmodule(at: "Leaf", of: submodule, holding: files, in: repository)
        try SnapshotHarness.runGit(["config", "-f", ".gitmodules", "submodule.Leaf.ignore", "all"], in: submodule)
        try SnapshotHarness.runGit(["commit", "-q", "-a", "-m", "two"], in: submodule)
        let folders = ["DerivedData/Core", ".build/Core", "Vendor/Unwatched"]
        for path in folders {
            try NestedCheckouts.addSubmodule(at: path, of: repository.root, holding: files, in: repository)
        }
        try repository.commit("two", day: 1)
        try repository.git(["update-index", "--assume-unchanged", "Vendor/Unwatched"])
        let clean = GitReader.read(packageRoot: repository.root)

        #expect(clean.isDirty == false)
        for path in folders + ["\(Self.folder)/Leaf"] {
            try repository.write(["\(path)/A.swift": WorkCopyHarness.changed])
            #expect(GitReader.read(packageRoot: repository.root).isDirty, "\(path)")
            try repository.write(["\(path)/A.swift": WorkCopyHarness.swift])
        }
        #expect(GitReader.read(packageRoot: repository.root) == clean)
    }

    @Test("in a package below the top level, only the submodules in its own folder count")
    func belowTheTop() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let files = ["A.swift": WorkCopyHarness.swift]
        try NestedCheckouts.addSubmodule(at: "Pkg/Deps/Core", of: repository.root, holding: files, in: repository)
        try repository.commit("two", day: 1)
        let package = repository.root.appendingPathComponent("Pkg")
        let clean = GitReader.read(packageRoot: package)
        try repository.write([Self.core: WorkCopyHarness.changed])
        let outside = GitReader.read(packageRoot: package)
        try repository.write(["Pkg/Deps/Core/New.swift": ""])
        let inside = GitReader.read(packageRoot: package)

        #expect(clean.isDirty == false && clean.packagePath == "Pkg")
        #expect(outside == clean)
        #expect(inside.isDirty)
    }

    @Test("reading writes nothing in a checkout's .git, even when the file dates git saved there are stale")
    func writesNothing() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let source = ["A.swift": WorkCopyHarness.swift]
        try NestedCheckouts.nest(source, at: "Local/Side", in: repository.root)
        let modules = repository.root.appendingPathComponent(".git/modules")
        let side = repository.root.appendingPathComponent("Local/Side")
        // Another file with the same bytes, so git has to look again.
        try repository.write([Self.core: WorkCopyHarness.swift, "Local/Side/A.swift": WorkCopyHarness.swift])
        let before = [modules, side].map(NestedCheckouts.state(of:))

        let stale = GitReader.read(packageRoot: repository.root)
        try repository.write(["\(Self.folder)/New.swift": ""])
        let added = GitReader.read(packageRoot: repository.root)

        #expect([modules, side].map(NestedCheckouts.state(of:)) == before)
        #expect(stale.dirtyHash != added.dirtyHash)
        // Stale dates are no change of their own.
        try SnapshotHarness.runGit(["status", "--porcelain"], in: side)
        #expect(GitReader.read(packageRoot: repository.root) == added)
    }

    @Test("an untracked nested repository's commit, edits and new files count, with a commit of its own or none")
    func nestedRepository() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let side = "Local/Side"
        let nested = repository.root.appendingPathComponent(side)
        var hashes: [String?] = []
        let read = { hashes.append(GitReader.read(packageRoot: repository.root).dirtyHash) }

        try repository.write(["\(side)/Side.swift": WorkCopyHarness.swift])
        try SnapshotHarness.runGit(["init", "-q"], in: nested)
        try SnapshotHarness.runGit(["add", "-A"], in: nested)
        read()
        try repository.write(["\(side)/Side.swift": WorkCopyHarness.changed])
        read()
        try SnapshotHarness.runGit(["commit", "-q", "-a", "-m", "one"], in: nested)
        read()
        try repository.write(["\(side)/Side.swift": WorkCopyHarness.swift])
        read()
        try repository.write(["\(side)/New.swift": WorkCopyHarness.swift])
        read()

        #expect(hashes.contains(nil) == false)
        #expect(Set(hashes).count == hashes.count)
    }

    @Test("""
        the submodules changed since a commit are the ones at another commit, added, or edited, but not one left \
        alone, named from the repository's top level for a package below it
        """)
    func changedSubmodules() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.write(["Packages/App/Package.swift": "// swift-tools-version: 6.0\n"])
        for path in ["Vendor/Edited", "Vendor/Same"] {
            try NestedCheckouts.addSubmodule(
                at: path,
                of: repository.root,
                holding: ["A.swift": WorkCopyHarness.swift],
                in: repository
            )
        }
        let base = try repository.commit("two", day: 1)
        let package = repository.root.appendingPathComponent("Packages/App")
        let before = try MutationChanges.submodules(of: package, since: base)

        try repository.write([Self.core: WorkCopyHarness.changed])
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try SnapshotHarness.runGit(["commit", "-q", "-a", "-m", "two"], in: submodule)
        try NestedCheckouts.addSubmodule(
            at: "Vendor/Added",
            of: repository.root,
            holding: ["A.swift": WorkCopyHarness.swift],
            in: repository
        )
        try repository.commit("three", day: 2)
        try repository.write(["Vendor/Edited/New.swift": WorkCopyHarness.swift, "Notes.txt": "a change\n"])
        let after = try MutationChanges.submodules(of: package, since: base)

        #expect(before.isEmpty)
        #expect(after == ["Vendor/Added", Self.folder, "Vendor/Edited"])
    }
}
