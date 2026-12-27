import Foundation
@testable import SwiftStatsCore
import Testing

/// Variables a user's shell or a hook exports to git (PRD §6.2, §7.13): the
/// ones that change how it reads pathspecs change nothing SwiftStats reads,
/// and git still gets the rest.
///
/// Exit tests: each child process exports a variable, which would reach every
/// test running beside it in this one.
@Suite("Git environment")
struct GitEnvironmentTests {
    /// A file of the repository's package.
    private static let shape = "Sources/Lib/Shape.swift"

    /// A repository whose two commits each change `func area()`.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        for day in 0...1 {
            try repository.write([shape: HistorySources.area(extra: "_ = \(day)\n        ")])
            try repository.commit("Change the area", day: day)
        }
        return repository
    }

    @Test(
        "SwiftPM's build folder is no change, whatever pathspec setting is exported",
        arguments: GitReader.pathspecVariables.sorted()
    )
    func buildFolder(variable: String) async {
        await #expect(processExitsWith: .success) { [variable] in
            let repository = try Self.repository()
            defer { repository.remove() }
            let clean = GitReader.read(packageRoot: repository.root)
            try repository.write([".build/lock": "1\n", "stats/db.sqlite": "1\n"])
            setenv(variable, "1", 1)

            #expect(clean.isDirty == false)
            #expect(GitReader.read(packageRoot: repository.root, ignoring: ["stats/db.sqlite"]) == clean)
        }
    }

    @Test(
        "a file moved but not committed keeps its history, whatever pathspec setting is exported",
        arguments: GitReader.pathspecVariables.sorted()
    )
    func movedFile(variable: String) async {
        await #expect(processExitsWith: .success) { [variable] in
            let repository = try Self.repository()
            defer { repository.remove() }
            // Not a Swift file, as its extension is written.
            try repository.write(["Sources/Lib/Notes.SWIFT": "Notes\n"])
            try repository.commit("Add notes", day: 2)
            try repository.move(Self.shape, to: "Sources/Lib/Shapes/Area.swift")
            try repository.git(["rm", "-q", "Sources/Lib/Notes.SWIFT"])
            let plain = try repository.history()
            setenv(variable, "1", 1)

            #expect(plain.family("func area()")?.allChanges == 2)
            #expect(try repository.history() == plain)
            #expect(try GitHistoryWalk.removedFiles(from: repository.root, since: "HEAD") == [Self.shape])
        }
    }

    @Test(
        "the mutation copy checks only the files with a filter or ident, whatever pathspec setting is exported",
        arguments: GitReader.pathspecVariables.sorted()
    )
    func flaggedFiles(variable: String) async {
        await #expect(processExitsWith: .success) { [variable] in
            let repository = try Self.repository()
            defer { repository.remove() }
            try repository.write([".gitattributes": "version.txt ident\n", "version.txt": "$Id$\n"])
            try repository.commit("Add the version", day: 2)
            setenv(variable, "1", 1)

            #expect(try MutationWorkCopy.flaggedPaths(of: repository.root) == ["version.txt"])
        }
    }

    @Test("git still gets the variable that names the repository, with a pathspec setting exported or without")
    func otherVariables() async {
        await #expect(processExitsWith: .success) {
            let repository = try Self.repository()
            defer { repository.remove() }
            let commit = try repository.git(["rev-parse", "HEAD"])
            let elsewhere = try SnapshotHarness.temporaryDirectory("GitEnvironment")
            defer { try? FileManager.default.removeItem(at: elsewhere) }
            #expect(GitReader.line(["rev-parse", "HEAD"], in: elsewhere) == nil)
            setenv("GIT_DIR", repository.root.appendingPathComponent(".git").path, 1)

            #expect(GitReader.line(["rev-parse", "HEAD"], in: elsewhere) == commit)
            setenv("GIT_LITERAL_PATHSPECS", "1", 1)
            #expect(GitReader.line(["rev-parse", "HEAD"], in: elsewhere) == commit)
        }
    }

    @Test("a submodule's changes are read in it, though a variable names the repository around it")
    func submoduleChanges() async {
        await #expect(processExitsWith: .success) {
            let repository = try Self.repository()
            defer { repository.remove() }
            try NestedCheckouts.addSubmodule(at: "Core", of: repository.root, holding: ["a.txt": ""], in: repository)
            try repository.commit("Add a submodule", day: 2)
            setenv("GIT_DIR", repository.root.appendingPathComponent(".git").path, 1)

            #expect(GitReader.read(packageRoot: repository.root).isDirty == false)
            try repository.write(["Core/b.txt": ""])
            #expect(GitReader.read(packageRoot: repository.root).isDirty)
        }
    }

    // Foundation would write the é as an e and an accent.
    @Test("a command with nothing to remove gets every variable byte for byte")
    func unchangedBytes() async {
        await #expect(processExitsWith: .success) {
            setenv("SWIFTSTATS_WORD", "caf\u{E9}", 1)

            let printed = try ProcessRunner.run(
                executable: "/usr/bin/printenv",
                arguments: ["SWIFTSTATS_WORD"],
                in: FileManager.default.temporaryDirectory,
                environment: [:],
                removing: ["SWIFTSTATS_ABSENT"]
            )

            #expect(printed == Data("caf\u{E9}\n".utf8))
        }
    }
}
