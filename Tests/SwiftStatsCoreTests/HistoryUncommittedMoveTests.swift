import Foundation
@testable import SwiftStatsCore
import Testing

/// Files moved, renamed or deleted without a commit (PRD §7.13, issue 132):
/// the commit's own code and history don't depend on them, so a function
/// that went to another file keeps its history before the move is committed.
@Suite("History of uncommitted moves")
struct HistoryUncommittedMoveTests {
    /// How a file is moved.
    enum Move: String, CaseIterable {
        /// On disk only, so the new file is untracked.
        case onDisk
        /// With `git mv`, so the move is staged.
        case staged
    }

    /// The file the moves start from.
    private static let shape = "Sources/Lib/Shape.swift"
    /// `shape` as its last commit leaves it.
    private static let fixed = HistorySources.area(extra: "_ = 1\n        ")

    /// A repository whose `area` was added in one commit and fixed in the
    /// next, beside a file that stays.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        try repository.write([
            shape: HistorySources.area(),
            "Sources/Lib/Keep.swift": "func keep() {}\n",
            "Sources/App/Main.swift": "func start() {}\n"
        ])
        try repository.commit("Add the shape", day: 0)
        try repository.write([shape: fixed])
        try repository.commit("Fix the shape", day: 1)
        return repository
    }

    /// Moves the file at `from` to `destination` as `how` says.
    private static func move(
        _ from: String,
        to destination: String,
        _ how: Move,
        in repository: HistoryRepository
    ) throws {
        if how == .staged {
            try repository.move(from, to: destination)
            return
        }
        let target = repository.root.appendingPathComponent(destination)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(at: repository.root.appendingPathComponent(from), to: target)
    }

    /// Deletes the file at `path` from the working tree alone.
    private static func delete(_ path: String, in repository: HistoryRepository) throws {
        try FileManager.default.removeItem(at: repository.root.appendingPathComponent(path))
    }

    /// Makes git run a filter that can't work on every file `pattern`
    /// matches, as when git-lfs isn't on the PATH, and commits it.
    private static func breakFilter(on pattern: String, in repository: HistoryRepository) throws {
        try repository.write([".gitattributes": "\(pattern) filter=broken\n"])
        try repository.commit("Filter some files", day: 2)
        try repository.git(["config", "filter.broken.clean", "false"])
        try repository.git(["config", "filter.broken.required", "true"])
    }

    @Test("a file moved but not committed keeps its functions' history, as committing the move does", arguments: [
        "Sources/Lib/Figure.swift", "Sources/Lib/Shapes/Shape.swift", "Sources/Lib/shape.swift"
    ], Move.allCases)
    func moved(destination: String, how: Move) throws {
        // Git can't see a change of case alone unless the move is staged.
        guard how == .staged || destination.lowercased() != Self.shape.lowercased() else {
            return
        }
        let repository = try Self.repository()
        defer { repository.remove() }
        let before = try repository.history()
        try Self.move(Self.shape, to: destination, how, in: repository)

        let history = try repository.history()
        let area = try #require(history.family("func area()"))

        #expect(area.file == destination)
        #expect(area.tracedBy == .key)
        #expect(area.allChanges == 2)
        #expect(area.allFixes == 1)
        #expect(area.firstSeen == before.family("func area()")?.firstSeen)
        #expect(history.commits == before.commits)
        #expect(history.commitLog == before.commitLog)
        #expect(history.fixCommits == before.fixCommits)
        #expect(history.warnings.isEmpty)

        try repository.commit("Move the shape", day: 2)
        #expect(try repository.history().family("func area()")?.allChanges == area.allChanges)
    }

    @Test("a function moved with a file, then renamed or edited, is joined as diff matches it")
    func movedAndChanged() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try Self.move(Self.shape, to: "Sources/Lib/Figure.swift", .onDisk, in: repository)

        try repository.write(["Sources/Lib/Figure.swift": HistorySources.area("surface", extra: "_ = 1\n        ")])
        let renamed = try #require(try repository.history().family("func surface()"))
        #expect(renamed.allChanges == 2)
        #expect(renamed.tracedBy == .bodyHash)

        try repository.write(["Sources/Lib/Figure.swift": HistorySources.area(extra: "_ = 2\n        ")])
        let edited = try #require(try repository.history().family("func area()"))
        #expect(edited.allChanges == 2)
        #expect(edited.tracedBy == .key)
    }

    @Test("a private function's history follows its file")
    func movedPrivate() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.write([Self.shape: "private func helper() -> Int { 1 }\n"])
        try repository.commit("Add the helper", day: 2)
        try Self.move(Self.shape, to: "Sources/Lib/Figure.swift", .onDisk, in: repository)

        let helper = try #require(try repository.history().family("func helper()"))

        #expect(helper.family.hasSuffix("@ Sources/Lib/Figure.swift"))
        #expect(helper.allChanges == 1)
        #expect(helper.tracedBy == .fileScopedKey)
    }

    @Test("a function whose file is deleted keeps its history in the file it went to, and the rest is not listed")
    func deleted() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let commits = try repository.history().commits
        try Self.delete(Self.shape, in: repository)

        let gone = try repository.history()
        #expect(gone.family("func area()") == nil)
        #expect(gone.commits == commits)

        try repository.write(["Sources/Lib/Keep.swift": "func keep() {}\n\n" + Self.fixed])
        let area = try #require(try repository.history().family("func area()"))
        #expect(area.file == "Sources/Lib/Keep.swift")
        #expect(area.allChanges == 2)
        #expect(area.tracedBy == .key)
    }

    @Test("a move to another target has no history until it is committed, as diff doesn't match across targets")
    func movedToAnotherTarget() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try Self.move(Self.shape, to: "Sources/App/Shape.swift", .onDisk, in: repository)

        #expect(try repository.history().family("func area()")?.tracedBy == .uncommitted)

        try repository.commit("Move the shape", day: 2)
        let area = try #require(try repository.history().family("func area()"))
        #expect(area.tracedBy == .moduleMovedKey)
        #expect(area.allChanges == 2)
    }

    @Test("a package in a subdirectory keeps the history of a file moved in it")
    func movedInSubdirectory() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let inner = "Packages/Inner"
        try repository.write([
            "\(inner)/Package.swift": "// swift-tools-version: 6.0\n",
            "\(inner)/\(Self.shape)": HistorySources.area()
        ])
        try repository.commit("Add the shape", day: 0)
        try Self.move("\(inner)/\(Self.shape)", to: "\(inner)/Sources/Lib/Figure.swift", .onDisk, in: repository)

        let report = try repository.scanner().scan(
            packageAt: repository.root.appendingPathComponent(inner),
            configurationFile: nil,
            toolchain: SnapshotHarness.toolchain,
            date: SnapshotHarness.date
        ).report

        let area = try #require(report.history?.family("func area()"))
        #expect(area.file == "Sources/Lib/Figure.swift")
        #expect(area.allChanges == 1)
    }

    @Test("a file still on disk that no target compiles stays out of the history, edited or not")
    func uncompiledStaysOut() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let fixture = "Tests/Fixtures/Sample/Sample.swift"
        try repository.write([fixture: "func sample() {}\n"])
        try repository.commit("Add a sample", day: 2)
        let clean = try repository.history()
        try repository.write([
            fixture: "func sample() { _ = 1 }\n",
            "Sources/Lib/Keep.swift": "func keep() { _ = 1 }\n"
        ])

        let dirty = try repository.history()

        #expect(clean.commits == 2)
        #expect(dirty.commitLog == clean.commitLog)
    }

    @Test("a sparse checkout's absent files aren't taken for deleted ones")
    func sparseCheckout() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.git(["update-index", "--skip-worktree", "Sources/App/Main.swift"])
        try Self.delete("Sources/App/Main.swift", in: repository)
        try repository.write(["Sources/App/Other.swift": "func start() {}\n"])

        let history = try repository.history()

        #expect(history.family("func start()")?.tracedBy == .uncommitted)
    }

    @Test("a file git can't read, other than a Swift one, doesn't stop the history")
    func brokenFilter() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.write(["Docs/image.png": "one\n"])
        try Self.breakFilter(on: "*.png", in: repository)
        try repository.write(["Docs/image.png": "another\n"])
        try Self.move(Self.shape, to: "Sources/Lib/Figure.swift", .onDisk, in: repository)

        let history = try repository.history()

        #expect(history.family("func area()")?.allChanges == 2)
        #expect(history.warnings.isEmpty)
    }

    @Test("when git can't say which files are gone, the rest keep their history and a warning says so")
    func brokenSwiftFilter() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try Self.breakFilter(on: "Keep.swift", in: repository)
        try repository.write(["Sources/Lib/Keep.swift": "func keep() { _ = 1 }\n"])
        try Self.move(Self.shape, to: "Sources/Lib/Figure.swift", .onDisk, in: repository)

        let history = try repository.history()

        #expect(history.family("func start()")?.allChanges == 1)
        #expect(history.family("func area()")?.tracedBy == .uncommitted)
        #expect(history.warnings.count == 1)
        #expect(history.warnings.first?.hasPrefix(HistoryCollector.removedFilesUnknown) == true)
    }

    @Test("a test file moved without a commit is still a function's test, and a deleted one isn't")
    func testFiles() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let tests = "Tests/LibTests/ShapeTests.swift"
        try repository.write([
            tests: "func testArea() {}\n",
            "Tests/LibTests/KeepTests.swift": "func testKeep() {}\n",
            Self.shape: HistorySources.area(extra: "_ = 2\n        ")
        ])
        try repository.commit("Test the shape", day: 2)

        try Self.move(tests, to: "Tests/LibTests/Shapes/ShapeTests.swift", .onDisk, in: repository)
        let moved = try #require(try repository.history().family("func area()"))
        #expect(moved.hasTests)
        #expect(moved.testChanges == 1)
        #expect(moved.anyTestChanges == 1)

        try Self.delete("Tests/LibTests/Shapes/ShapeTests.swift", in: repository)
        let deleted = try #require(try repository.history().family("func area()"))
        #expect(deleted.hasTests == false)
        #expect(deleted.testChanges == 0)
        #expect(deleted.anyTestChanges == 1)
    }
}
