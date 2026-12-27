import Foundation
@testable import SwiftStatsCore
import Testing

/// What a failed warm build says of the copy it ran in (issue 63): that a
/// clone holds only the repository, naming the ignored files and folders
/// it lacks, and that a copy of a package outside git holds the package
/// alone (`MutationRunFailureTests`).
@Suite("Mutation work copy left out")
struct MutationWorkCopyLeftOutTests {
    /// What every failure in a clone says.
    private static let held = "the copy it ran in holds only this repository, so a local package outside it that "
        + "is given by a relative path is missing, and so are most files git ignores and the repository's own "
        + "settings, such as core.autocrlf"
    /// The package's source file.
    private static let library = "Sources/Lib/A.swift"

    /// The collector's failure in `repository`'s package at `path`, whose
    /// warm build prints nothing and exits 1.
    private static func failure(in repository: HistoryRepository, at path: String) throws -> String? {
        var scenario = FakeMutator.Scenario()
        scenario.buildStatus = 1
        let fake = try FakeMutator.make(scenario)
        defer { fake.remove() }
        let root = path.isEmpty ? repository.root : repository.root.appendingPathComponent(path)
        return MutationAdapter.run(MutationJob(
            request: .full,
            base: nil,
            mutator: fake.mutator,
            swift: fake.swift,
            root: root,
            git: GitReader.read(packageRoot: root),
            scanned: [:],
            ignoring: [],
            settings: nil
        ))
        .status.reason
    }

    @Test("a warm build that fails says what the copy holds, and nothing more when nothing git ignores is missing")
    func nothingLeftOut() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        // A Swift file and a build folder git ignores, which SwiftMutator
        // lists and never lists.
        try repository.write([".gitignore": "Gen/\n.build/\n.DS_Store\n", Self.library: WorkCopyHarness.swift])
        try repository.commit("one", day: 0)
        try repository.write(["Gen/G.swift": WorkCopyHarness.swift, ".build/x": "", ".DS_Store": ""])

        #expect(try Self.failure(in: repository, at: "")
            == "the warm build (`swift build --build-tests`) exited 1; " + Self.held)
    }

    @Test("it names the files of a repository inside that couldn't be read, too")
    func unreadable() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([".gitignore": "*.gen\n", Self.library: WorkCopyHarness.swift])
        try repository.commit("one", day: 0)
        try repository.write(["a.gen": ""])
        try NestedCheckouts.nest(["closed.txt": ""], at: "Local/Side", in: repository.root)
        chmod(repository.root.appendingPathComponent("Local/Side/closed.txt").path, 0)

        #expect(try Self.failure(in: repository, at: "")?.hasSuffix(
            Self.held + ". Left out, since git ignores them: `a.gen`. Left out, since they can't be read: "
                + "`Local/Side/closed.txt`"
        ) == true)
    }

    @Test("""
        it names the ignored files and folders the copy lacks, five at most: a folder ignored whole once, the \
        package's before the repository's, hidden ones last
        """)
    func named() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([
            ".gitignore": "*.gen\nCache/\n.env\nClone/\n",
            "Packages/App/Package.swift": "// swift-tools-version: 6.0\n",
            "Packages/App/\(Self.library)": WorkCopyHarness.swift
        ])
        try repository.commit("one", day: 0)
        try repository.write([
            "A.gen": "", "B.gen": "", "C.gen": "", ".env": "", "Packages/App/Cache/x/a.json": "",
            "Packages/App/Cache/x/b.json": "", "Packages/App/Sources/Lib/z.gen": ""
        ])
        try NestedCheckouts.nest(["a.txt": ""], at: "Clone", in: repository.root)

        #expect(try Self.failure(in: repository, at: "Packages/App")?.hasSuffix(
            Self.held + ". Left out, since git ignores them, from the repository's top folder: "
                + "`Packages/App/Cache/`, `Packages/App/Sources/Lib/z.gen`, `A.gen`, `B.gen`, `C.gen` and 2 more"
        ) == true)
    }
}
