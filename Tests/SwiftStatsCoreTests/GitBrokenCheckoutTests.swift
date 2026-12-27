import Foundation
@testable import SwiftStatsCore
import Testing

/// The git state of a package with a checkout git can't compare, or can't
/// list (PRD §6.2, issue 63): reading it ends, it counts as a change, and
/// two states of its files are two changes.
@Suite("Git broken checkouts")
struct GitBrokenCheckoutTests {
    /// Something to put in place of a submodule's `.git`.
    enum Entry: CaseIterable {
        /// A link to nothing.
        case danglingLink
        /// A folder that holds nothing.
        case emptyFolder
        /// A file naming a folder that isn't there.
        case missingFolder
        /// A file git can't read.
        case text

        /// Makes it at `url`, replacing what is there.
        func write(at url: URL) throws {
            let files = FileManager.default
            try files.removeItem(at: url)
            switch self {
            case .danglingLink:
                try files.createSymbolicLink(atPath: url.path, withDestinationPath: "nowhere")

            case .emptyFolder:
                try files.createDirectory(at: url, withIntermediateDirectories: false)

            case .missingFolder:
                try Data("gitdir: ../../.git/modules/nowhere\n".utf8).write(to: url)

            case .text:
                try Data("text\n".utf8).write(to: url)
            }
        }
    }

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

    /// The hashes of the package's changes as it is, once the file at
    /// `path` holds other text, and once a file was added beside that.
    private static func hashes(of repository: HistoryRepository, editing path: String) throws -> [String] {
        let read = { GitReader.read(packageRoot: repository.root).dirtyHash }
        var hashes = [read()]
        try repository.write([path: WorkCopyHarness.changed])
        hashes.append(read())
        try repository.write([path + ".more": ""])
        hashes.append(read())
        return hashes.compactMap(\.self)
    }

    @Test(
        """
        a submodule whose .git git doesn't accept is read once, not without end, and always counts as changed, by \
        its files on disk
        """,
        .timeLimit(.minutes(1)),
        arguments: Entry.allCases
    )
    func unaccepted(_ entry: Entry) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try entry.write(at: submodule.appendingPathComponent(".git"))
        #expect(mkfifo(submodule.appendingPathComponent("pipe").path, 0o600) == 0)

        let first = GitReader.read(packageRoot: repository.root)
        try repository.write(["\(Self.folder)/.build/x": "", "\(Self.folder)/.swiftstats/x": ""])
        let built = GitReader.read(packageRoot: repository.root)
        let hashes = try Self.hashes(of: repository, editing: Self.core)

        #expect(first.isDirty && built == first)
        #expect(Set(hashes).count == 3)
        #expect(try GitReader.changedSubmodules(in: repository.root) == [Self.folder])
        #expect(try MutationWorkCopy.checkouts(in: repository.root) == [Self.folder])
    }

    @Test("a change in a submodule beside a broken one counts too, and is named with it")
    func beside() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        for path in ["Vendor/Clean", "Vendor/Other"] {
            try NestedCheckouts.addSubmodule(
                at: path,
                of: repository.root,
                holding: ["A.swift": WorkCopyHarness.swift],
                in: repository
            )
        }
        try repository.commit("two", day: 1)
        try Entry.emptyFolder.write(at: repository.root.appendingPathComponent("\(Self.folder)/.git"))

        let hashes = try Self.hashes(of: repository, editing: "Vendor/Other/A.swift")

        #expect(Set(hashes).count == 3)
        #expect(try GitReader.changedSubmodules(in: repository.root) == [Self.folder, "Vendor/Other"])
    }

    @Test("a folder git answers for from the repository around it isn't a checkout inside itself")
    func listsItself() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let submodule = repository.root.appendingPathComponent(Self.folder)
        try Entry.emptyFolder.write(at: submodule.appendingPathComponent(".git"))

        let listed = try GitReader.run(["ls-files", "--stage"], in: submodule)

        #expect(GitReader.text(of: listed)?.hasSuffix("\t./\n") == true)
        #expect(try MutationWorkCopy.checkouts(in: submodule).isEmpty)
        #expect(try GitReader.changedSubmodules(in: submodule).isEmpty)
    }

    @Test("a copied submodule folder, whose git answers for the first one, is told apart by its own files")
    func copied() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try FileManager.default.copyItem(
            at: repository.root.appendingPathComponent(Self.folder),
            to: repository.root.appendingPathComponent("Vendor/Copy")
        )

        let hashes = try Self.hashes(of: repository, editing: "Vendor/Copy/Core.swift")

        #expect(Set(hashes).count == 3)
    }

    @Test(
        """
        a submodule whose .git leads to another one's repository, or whose repository names another folder, always \
        counts as changed, by its own files
        """,
        arguments: ["copy", "--local", "--worktree"]
    )
    func anothers(_ kind: String) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let twin = "Vendor/Twin"
        let files = ["Core.swift": "let twin = 1\n"]
        try NestedCheckouts.addSubmodule(at: twin, of: repository.root, holding: files, in: repository)
        try repository.commit("two", day: 1)
        let submodule = repository.root.appendingPathComponent(Self.folder)
        let other = repository.root.appendingPathComponent(twin)
        if kind == "copy" {
            // At the twin's commit too, so nothing but its files differs.
            let commit = try SnapshotHarness.runGit(["rev-parse", "HEAD"], in: other)
            try repository.git(["update-index", "--cacheinfo", "160000,\(commit),\(Self.folder)"])
            try repository.git(["commit", "-q", "-m", "three"])
            try FileManager.default.removeItem(at: submodule)
            try FileManager.default.copyItem(at: other, to: submodule)
        } else {
            // To a folder with the same files, where git finds no change.
            let same = repository.root.appendingPathComponent(".git/same")
            try FileManager.default.copyItem(at: submodule, to: same)
            try SnapshotHarness.runGit(["config", "extensions.worktreeConfig", "true"], in: submodule)
            try SnapshotHarness.runGit(["config", kind, "core.worktree", same.path], in: submodule)
        }

        let hashes = try Self.hashes(of: repository, editing: Self.core)

        #expect(Set(hashes).count == 3)
        #expect(try GitReader.changedSubmodules(in: repository.root) == [Self.folder])
    }

    @Test("a store kept in a submodule git can't compare is no change of its files")
    func store() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try Entry.text.write(at: repository.root.appendingPathComponent("\(Self.folder)/.git"))
        let store = "\(Self.folder)/Stats/stats.sqlite"
        try repository.write([store: "one"])
        let read = { GitReader.read(packageRoot: repository.root, ignoring: [store]).dirtyHash }

        let before = read()
        try repository.write([store: "two", store + "-wal": "wal"])

        #expect(before != nil && read() == before)
        #expect(GitReader.read(packageRoot: repository.root).dirtyHash != before)
    }

    @Test("a nested repository without a commit is told apart by its files, whichever hash it uses")
    func sha256() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let side = repository.root.appendingPathComponent("Side")
        try repository.write(["Side/A.swift": WorkCopyHarness.swift, "Side/.gitignore": "*.gen\n"])
        try SnapshotHarness.runGit(["init", "-q", "--object-format=sha256"], in: side)
        try SnapshotHarness.runGit(["add", "-A"], in: side)

        let before = GitReader.read(packageRoot: repository.root)
        try repository.write(["Side/data.gen": ""])
        let ignored = GitReader.read(packageRoot: repository.root)
        let hashes = try Self.hashes(of: repository, editing: "Side/A.swift")

        // Compared with git, so a file it ignores is none.
        #expect(ignored == before)
        #expect(Set(hashes).count == 3)
    }

    @Test("a file whose name isn't UTF-8 hides no submodule's change, nor fails the listing of the checkouts")
    func oddName() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.stage("text", at: Data("bad".utf8) + [0xFF])
        try repository.git(["commit", "-q", "-m", "two"])

        let hashes = try Self.hashes(of: repository, editing: Self.core)

        #expect(Set(hashes).count == 3)
        #expect(try MutationWorkCopy.checkouts(in: repository.root) == [Self.folder])
        #expect(try MutationChanges.submodules(of: repository.root, since: "HEAD") == [Self.folder])
    }

    @Test("an index git can't read is a change of a package with submodules; without any it reads as it always has")
    func unreadableIndex() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let plain = try HistoryRepository()
        defer { plain.remove() }
        try plain.commit("one", day: 0)
        for root in [repository.root, plain.root] {
            try Data("no index".utf8).write(to: root.appendingPathComponent(".git/index"))
        }

        let hashes = try Self.hashes(of: repository, editing: Self.core)

        #expect(Set(hashes).count == 3)
        #expect(GitReader.read(packageRoot: plain.root).isDirty == false)
        #expect(throws: ScanError.self) {
            try GitReader.changedSubmodules(in: repository.root)
        }
        #expect(throws: MutationFailure.self) {
            try MutationWorkCopy.checkouts(in: repository.root)
        }
    }
}
