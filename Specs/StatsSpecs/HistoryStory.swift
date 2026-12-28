import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository whose commits each change one
/// function, `total()`.
struct HistoryStory {
    /// One commit, which changes the function.
    struct Change {
        /// Its message, whose bytes needn't be UTF-8.
        let message: Data
        /// The branch it is made on, or nil for the main line.
        let branch: String?
        /// The number of the one line it changes, or nil for all of them.
        let line: Int?
        /// The other file it changes, or nil for none.
        let otherFile: String?
    }

    /// Describes the package from its files, as `CloneStory.Describer` does:
    /// the function's target, and those the manifest names, which must have
    /// a file, as SwiftPM demands.
    private struct Describer: PackageDescriber {
        /// The files of the target `name` in the package at `root`.
        private static func files(of name: String, at root: URL) throws -> [String] {
            let folder = "Sources/\(name)"
            let found = try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)
            guard let found, found.isEmpty == false else {
                let reason = "error: Source files for target \(name) should be located under '\(folder)'"
                throw ScanError.commandFailed("swift package describe", 1, reason)
            }
            return found.map { "\(folder)/\($0)" }
        }

        /// The test targets of the package at `root`: the folders in `Tests`.
        private static func testTargets(at root: URL) -> [DescribedTarget] {
            names(in: root.appendingPathComponent("Tests")).map { name in
                DescribedTarget(
                    name: name,
                    type: "test",
                    moduleType: "SwiftTarget",
                    path: "Tests/\(name)",
                    sources: names(in: root.appendingPathComponent("Tests/\(name)")).filter { $0.hasSuffix(".swift") }
                )
            }
        }

        /// What `folder` holds, sorted; nothing when there is no such folder.
        private static func names(in folder: URL) -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
        }

        /// The package at `root`.
        func describePackage(at root: URL) throws -> DescribedPackage {
            let manifest = try String(contentsOf: root.appendingPathComponent("Package.swift"), encoding: .utf8)
            let named = manifest.matches(of: /\.target\(name: "(\w+)"\)/).map { String($0.output.1) }
            let paths = try (["Lib"] + named).flatMap { try Self.files(of: $0, at: root) }
            let code = CloneStory.Describer(paths: paths).describePackage(at: root)
            return DescribedPackage(name: code.name, targets: code.targets + Self.testTargets(at: root))
        }
    }

    /// The function's file.
    private static let path = "Sources/Lib/Total.swift"
    /// How many lines of the function a commit can change by themselves.
    static let lineCount = 3
    /// How a scenario writes the function.
    static let function = "total()"

    /// The repository.
    private let repository: StoryRepository
    /// How many commits changed the function: the day of the next one.
    private let changes: Int

    /// A repository with a commit for each of `commits`, oldest first. The
    /// ones in a row on one branch are merged after the last of them.
    init(changes commits: [Change]) throws {
        repository = try StoryRepository()
        changes = commits.count
        var values = Array(repeating: 0, count: Self.lineCount)
        for (day, commit) in commits.enumerated() {
            if let branch = commit.branch, day == 0 || commits[day - 1].branch != branch {
                try repository.start(branch, day: day)
            }
            for index in values.indices where commit.line == nil || commit.line == index + 1 {
                values[index] = day
            }
            let lines = values.enumerated().map { "    let part\($0.offset + 1) = \($0.element)\n" }.joined()
            let source = "func \(Self.function) -> Int {\n\(lines)    return part1 + part2 + part3\n}\n"
            if let file = commit.otherFile {
                try repository.write([file: "func day\(day)() {}\n"], in: repository.root)
            }
            try repository.commit(source, at: Self.path, message: commit.message, day: day)
            if let branch = commit.branch, day == commits.count - 1 || commits[day + 1].branch != branch {
                try repository.merge(branch, day: day)
            }
        }
    }

    /// Writes a file with a test at `path`, and doesn't commit it.
    func writeTest(at path: String) throws {
        try repository.write([path: "func testTotal() {}\n"], in: repository.root)
    }

    /// Commits a file at `path`, whose bytes needn't be UTF-8.
    func addFile(at path: Data) throws {
        try repository.commitFile(at: path, day: changes)
    }

    /// Commits a target `name` whose one file is at `path`, as `addFile`
    /// does: the working tree stays at the commit before.
    func addTarget(_ name: String, file path: Data) throws {
        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(name: "Package", targets: [.target(name: "Lib"), .target(name: "\(name)")])

            """
        try repository.stage(manifest, at: Data("Package.swift".utf8), day: changes)
        try addFile(at: path)
    }

    /// Sets the repository's git setting `name` to `value`.
    func set(_ name: String, to value: String) throws {
        try repository.set(name, to: value)
    }

    /// The history a scan reads.
    func history() throws -> HistoryReport {
        let scanner = SnapshotScanner(
            scanner: PackageScanner(
                describer: CloneStory.Describer(paths: [Self.path]),
                tools: ToolLocator { _ in nil }
            ),
            build: SwiftStatsBuild(identity: "specs", label: nil)
        )
        let report = try scanner.scan(
            packageAt: repository.root,
            configurationFile: nil,
            toolchain: Toolchain(swiftVersion: "specs", swiftlySelection: nil, sdkVersion: nil),
            date: Date()
        ).report
        guard let history = report.history else {
            let status = report.collectors.first { $0.name == HistoryCollector.name }
            throw StepFailure("There is no history: \(status?.reason ?? "no reason given").")
        }
        return history
    }

    /// What a report on the last commit says of the signal `name`.
    func signal(_ name: SignalName) throws -> SignalResult {
        let workspace = try workspace()
        let signals = try workspace.signals(id: try workspace.scanWorkingTree().id)
        guard let signal = signals.first(where: { $0.name == name }) else {
            throw StepFailure("The report has no signal \(name.rawValue).")
        }
        return signal
    }

    /// The diff of the first commit with the last.
    func diff() throws -> SnapshotDiffReport {
        let commits = try repository.commits()
        guard let first = commits.first, let last = commits.last else {
            throw StepFailure("The repository has no commit.")
        }
        let workspace = try workspace()
        let (older, newer) = try workspace.diffSnapshotIDs(
            older: first,
            newer: last,
            includeDirty: false,
            rescan: false
        )
        return try workspace.diff(older: older, newer: newer)
    }

    /// What a backfill of every commit makes of each, oldest first.
    func backfill() throws -> [BackfillStep] {
        let plan = BackfillPlan(selection: .every(1), since: nil, maximumCommits: nil, rerun: false, withTools: false)
        return try workspace().backfill(plan) { _ in /* The steps come back. */ }
    }

    /// The repository's package with a store of its own.
    private func workspace() throws -> SnapshotWorkspace {
        try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: nil,
            build: SwiftStatsBuild(identity: "specs", label: nil),
            describer: Describer(),
            tools: ToolLocator { _ in nil }
        )
    }

    /// Removes the repository.
    func remove() {
        repository.remove()
    }
}
