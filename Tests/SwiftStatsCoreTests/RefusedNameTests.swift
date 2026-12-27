import Foundation
@testable import SwiftStatsCore
import Testing

/// Scans of a past commit that holds a file whose path isn't UTF-8, which
/// macOS refuses (PRD §10): `diff` and `backfill` leave it out and say so.
/// The file is put straight into git's index, since the disk can't hold it.
@Suite("Commits with names macOS refuses")
struct RefusedNameTests {
    /// Can't describe a package that pins a toolchain, as `swift` can't when
    /// the pinned one isn't installed.
    private struct PinnedDescriber: PackageDescriber {
        func describePackage(at packageRoot: URL) throws -> DescribedPackage {
            guard RevisionExport.toolchainPins(of: packageRoot).isEmpty else {
                throw ScanError.commandFailed("swift", 1, "the toolchain isn't installed")
            }
            return HistoryRepository.DiskDescriber().describePackage(at: packageRoot)
        }
    }

    /// Refuses the package anywhere but at `root`, as SwiftPM does an export
    /// that lacks a target's only source.
    private struct RefusingDescriber: PackageDescriber {
        /// The working tree.
        let root: URL

        func describePackage(at packageRoot: URL) throws -> DescribedPackage {
            guard packageRoot.lastPathComponent == root.lastPathComponent else {
                throw RefusedNameTests.sourceless
            }
            return HistoryRepository.DiskDescriber().describePackage(at: packageRoot)
        }
    }

    /// What SwiftPM says of a target with no source.
    private static let sourceless = ScanError.commandFailed("swift", 1, "error: no source files for target Only")
    /// The note naming the one file left out, `latinPath`.
    private static let note = "left out 1 file whose path isn't UTF-8, which macOS can't hold: "
        + #"`Sources/Lib/caf\xE9.swift`"#
    /// `Sources/Lib/caf\xE9.swift`, in Latin-1.
    private static let latinPath = Data("Sources/Lib/caf".utf8) + [0xE9] + Data(".swift".utf8)

    /// A repository of two commits, the second adding a file at each of
    /// `paths`, and the two commits.
    private static func repository(adding paths: [Data]) throws -> (HistoryRepository, [String]) {
        let repository = try HistoryRepository()
        try repository.write(["Sources/Lib/One.swift": "func one() -> Int { 1 }\n", ".gitignore": ".swiftstats\n"])
        let first = try repository.commit("One", day: 0)
        for path in paths {
            try repository.stage("func lost() -> Int { 1 }\n", at: path)
        }
        try repository.git(["commit", "-q", "-m", "Two"], environment: HistoryRepository.dated(1))
        return (repository, [first, try repository.git(["rev-parse", "HEAD"])])
    }

    /// A workspace on `repository` whose exports can't be described.
    private static func refusing(_ repository: HistoryRepository) throws -> SnapshotWorkspace {
        try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: nil,
            build: SnapshotHarness.build,
            describer: RefusingDescriber(root: repository.root),
            tools: SnapshotHarness.noTools
        )
    }

    /// `text` as Latin-1 bytes.
    private static func latin(_ text: String) throws -> Data {
        try #require(text.data(using: .isoLatin1))
    }

    @Test("diff scans the commit without the file, and warns of it each time")
    func diff() throws {
        let (repository, commits) = try Self.repository(adding: [Self.latinPath])
        defer { repository.remove() }
        let workspace = try repository.workspace()

        let scanned = try workspace.diffSnapshotIDs(
            older: commits[0],
            newer: commits[1],
            includeDirty: false,
            rescan: false
        )
        let first = try workspace.diff(older: scanned.older, newer: scanned.newer)
        let second = try workspace.diff(older: scanned.newer, newer: scanned.older)
        let same = try workspace.diff(older: scanned.newer, newer: scanned.newer)

        #expect(first.warnings == ["the newer snapshot " + Self.note])
        #expect(second.warnings == ["the older snapshot " + Self.note])
        #expect(same.warnings == ["the older snapshot " + Self.note])
        #expect(try workspace.store.report(id: scanned.newer).warnings.map(\.message) == ["export: " + Self.note])
        #expect(try workspace.store.report(id: scanned.older).warnings.isEmpty)
    }

    @Test("backfill scans the commit without the file, its step saying so")
    func backfill() throws {
        let (repository, commits) = try Self.repository(adding: [Self.latinPath])
        defer { repository.remove() }
        let plan = BackfillPlan(selection: .every(1), since: nil, maximumCommits: nil, rerun: false, withTools: false)

        let steps = try repository.workspace().backfill(plan) { _ in /* The steps come back. */ }

        #expect(steps.map(\.commit) == commits)
        #expect(steps.map(\.action) == [.scanned, .scanned])
        #expect(steps.map(\.note) == [nil, Self.note])
    }

    @Test("""
        an export leaves out a file, a link, a submodule and everything in a folder named in other bytes, and \
        nothing else: a link to such a name stays, and so does the repository's own index
        """)
    func exportWithoutThem() throws {
        let refused = try ["Sources/Lib/caf\u{E9}.swift", "bad\u{FF}.txt", "fold\u{E9}/a.txt", "fold\u{E9}/b.txt"]
            .map(Self.latin)
        let (repository, commits) = try Self.repository(adding: refused + [Data("kept.txt".utf8)])
        defer { repository.remove() }
        // A link and a submodule each, whose names are refused, and a link
        // whose target alone is.
        let target = repository.root.appendingPathComponent("target")
        try Self.latin("to\u{E9}").write(to: target)
        let link = try repository.git(["hash-object", "-w", "target"])
        let entries = try [
            Self.latin("120000 \(link)\tlink\u{E9}"),
            Self.latin("160000 \(commits[0])\tsub\u{E9}"),
            Self.latin("120000 \(link)\tlink")
        ]
        let list = repository.root.appendingPathComponent("entries")
        try Data(entries.flatMap { $0 + [0] }).write(to: list)
        _ = try ProcessRunner.run(
            executable: GitReader.git,
            arguments: ["update-index", "-z", "--index-info"],
            in: repository.root,
            environment: [:],
            input: list
        )
        try repository.git(["commit", "-q", "-m", "Three"], environment: HistoryRepository.dated(2))
        let commit = try repository.git(["rev-parse", "HEAD"])
        let index = repository.root.appendingPathComponent(".git/index")
        let before = try Data(contentsOf: index)

        let export = try RevisionExport.export(commit: commit, packagePath: "", from: repository.root)
        defer { ScratchRegistry.shared.remove(RevisionExport.workDirectory(of: export.package)) }

        let names = try FileManager.default.subpathsOfDirectory(atPath: export.package.path).sorted()
        #expect(names == [
            ".gitignore", "Package.swift", "Sources", "Sources/Lib", "Sources/Lib/One.swift", "kept.txt", "link"
        ])
        #expect(try Data(contentsOf: index) == before)
        #expect(export.refused.paths.map(RefusedNames.escaped) == [
            #"Sources/Lib/caf\xE9.swift"#, #"bad\xFF.txt"#, #"fold\xE9/a.txt"#, #"fold\xE9/b.txt"#, #"link\xE9"#,
            #"sub\xE9"#
        ])
        let work = RevisionExport.workDirectory(of: export.package)
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path) == [export.package.lastPathComponent])
    }

    @Test("the note names five files at most, each as text a path can't be mistaken for")
    func note() throws {
        let paths = try ["a\u{E9}", "b\\\u{E9}", "c\n\u{E9}`", "d\u{E9}", "e\u{E9}", "f\u{E9}", "g\u{E9}"]
            .map(Self.latin)

        #expect(RefusedNames(paths: []).note == nil)
        #expect(RefusedNames(paths: []).warning == nil)
        #expect(RefusedNames(paths: paths).note == "left out 7 files whose paths aren't UTF-8, which macOS can't hold: "
            + #"`a\xE9`, `b\\\xE9`, `` c\x0A\xE9` ``, `d\xE9`, `e\xE9` and 2 more"#)
        #expect(RefusedNames.escaped(Data("caf\u{E9}/\u{65E5}".utf8) + [0xE6, 0x97, 0x2F, 0xC0, 0x80]) ==
            #"caf\#u{E9}/\#u{65E5}\xE6\x97/\xC0\x80"#)
    }

    @Test("only the warning an export stored is read back as its note")
    func storedNote() throws {
        let warning = try #require(RefusedNames(paths: [Self.latinPath]).warning)

        #expect(RefusedNames.note(in: warning) == Self.note)
        #expect(RefusedNames.note(in: ScanWarning(file: "a.swift", message: warning.message)) == nil)
        #expect(RefusedNames.note(in: ScanWarning(file: nil, message: "index: left out 1 file")) == nil)
    }

    @Test("backfill's step says both what was left out and that the toolchain pin was")
    func backfillPinned() throws {
        let (repository, _) = try Self.repository(adding: [Self.latinPath])
        defer { repository.remove() }
        try repository.stage("0.0.1\n", at: Data(".swift-version".utf8))
        try repository.git(["commit", "-q", "-m", "Three"], environment: HistoryRepository.dated(2))
        let commit = try repository.git(["rev-parse", "HEAD"])
        let git = GitState(commit: commit, branch: nil, isDirty: false, dirtyHash: nil, packagePath: "")
        let packageScanner = PackageScanner(describer: PinnedDescriber(), tools: SnapshotHarness.noTools)
        let scanner = SnapshotScanner(scanner: packageScanner, build: SnapshotHarness.build)

        let scanned = try repository.workspace().scanExport(
            commit,
            git: git,
            scanner: scanner,
            history: .skipped("not needed")
        )

        #expect(scanned.note == Self.note + "; scanned without its .swift-version toolchain pin")
        #expect(scanned.snapshot.report.warnings.map(\.message) == ["export: " + Self.note])
    }

    @Test("a scan that fails says which files the export left out after its reason, in diff and in backfill")
    func failure() throws {
        let (repository, commits) = try Self.repository(adding: [Self.latinPath])
        defer { repository.remove() }
        let workspace = try Self.refusing(repository)
        let failed = ScanError.exportIncomplete(Self.sourceless.description, Self.note)
        let plan = BackfillPlan(selection: .every(1), since: nil, maximumCommits: nil, rerun: false, withTools: false)

        let steps = try workspace.backfill(plan) { _ in /* The steps come back. */ }

        #expect(steps.map(\.action) == [.failed, .failed])
        #expect(steps.map(\.note) == [Self.sourceless.description, failed.description])
        #expect(failed.description == "`swift` exited with status 1: `error: no source files for target Only`; "
            + "the export " + Self.note)
        #expect(throws: failed) {
            _ = try workspace.diffSnapshotIDs(older: commits[1], newer: commits[1], includeDirty: false, rescan: false)
        }
        // A commit that lacks no file keeps its error as it is.
        #expect(throws: Self.sourceless) {
            _ = try workspace.diffSnapshotIDs(older: commits[0], newer: commits[0], includeDirty: false, rescan: false)
        }
    }

    @Test("so does one that fails again without its toolchain pin")
    func failurePinned() throws {
        let (repository, _) = try Self.repository(adding: [Self.latinPath])
        defer { repository.remove() }
        try repository.stage("0.0.1\n", at: Data(".swift-version".utf8))
        try repository.git(["commit", "-q", "-m", "Three"], environment: HistoryRepository.dated(2))
        let commit = try repository.git(["rev-parse", "HEAD"])

        #expect(throws: ScanError.exportIncomplete(Self.sourceless.description, Self.note)) {
            _ = try Self.refusing(repository).diffSnapshotIDs(
                older: commit,
                newer: commit,
                includeDirty: false,
                rescan: false
            )
        }
    }
}
