import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository of one commit, which is scanned
/// before one more file is written in it.
struct WorkingTreeStory {
    /// What the report makes of the scan afterwards.
    enum Report: Equatable {
        /// It shows the scan.
        case shown
        /// It asks for a new one, since the working tree has changed.
        case outOfDate
    }

    /// The repository.
    private let repository: StoryRepository

    /// A new, empty repository.
    init() throws {
        repository = try StoryRepository()
    }

    /// Commits `version` with `submodules`, by folder, each with its files,
    /// scans it, writes the file at `path` and asks for the report.
    func report(
        of version: CloneStory.Version,
        submodules: [String: [String: String]],
        writing path: String
    ) throws -> Report {
        for (folder, files) in submodules.sorted(by: { $0.key < $1.key }) {
            try repository.addSubmodule(at: folder, holding: files)
        }
        try repository.commit(version, day: 0)
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.root,
            configurationFile: nil,
            storeOverride: nil,
            build: SwiftStatsBuild(identity: "specs", label: nil),
            describer: CloneStory.Describer(paths: version.files.keys.filter { $0.hasSuffix(".swift") }.sorted()),
            tools: ToolLocator { _ in nil }
        )
        let scanned = try workspace.scanWorkingTree(history: .skipped("not needed")).id
        let file = repository.root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("// Written after the scan.\n".utf8).write(to: file)
        do {
            let reported = try workspace.reportSnapshotID(revision: nil)
            try expect(reported == scanned, "The report shows another scan.")
            return .shown
        } catch StoreError.workingTreeChanged {
            return .outOfDate
        }
    }

    /// Removes the repository.
    func remove() {
        repository.remove()
    }
}
