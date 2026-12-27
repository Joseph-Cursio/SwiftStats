import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package that depends on another by a relative path, both in
/// folders the scenario names, in a git repository of two commits. SwiftPM
/// itself reads the manifests, since how it names a package is the point.
struct FolderStory {
    /// The folder of the package depended on, and so its name.
    private static let library = "Kit"
    /// The function the second commit adds, as a report names it.
    static let addedFunction = "later()"

    /// The repository.
    private let repository: StoryRepository
    /// The package's folder.
    private let package: URL

    /// A package in `package` that depends on the one in the folder `Kit`
    /// by `path`, in the repository `folder`. The folders are given from
    /// the scenario's own.
    init(package: String, dependingOn path: String, repository folder: String) throws {
        repository = try StoryRepository(folder: folder)
        self.package = repository.folder.appendingPathComponent(package)
        let name = package.split(separator: "/").last.map(String.init) ?? package
        let product = ".product(name: \"\(Self.library)\", package: \"\(Self.library)\")"
        let dependency = ".package(path: \"\(path)\")"
        try repository.write([
            "\(Self.library)/Package.swift": Self.manifest(Self.library, dependencies: "", products: ""),
            "\(Self.library)/Sources/\(Self.library)/Kit.swift": "public func kit() -> Int { 1 }\n",
            "\(package)/Package.swift": Self.manifest(name, dependencies: dependency, products: product),
            "\(package)/Sources/\(name)/One.swift": "func one() -> Int { 1 }\n"
        ], in: repository.folder)
        try repository.commitAll(day: 0)
        let later = "\(package)/Sources/\(name)/Later.swift"
        try repository.write([later: "func \(Self.addedFunction) -> Int { 2 }\n"], in: repository.folder)
        try repository.commitAll(day: 1)
    }

    /// The manifest of a package `name` with a library of that name.
    private static func manifest(_ name: String, dependencies: String, products: String) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "\(name)",
            products: [.library(name: "\(name)", targets: ["\(name)"])],
            dependencies: [\(dependencies)],
            targets: [.target(name: "\(name)", dependencies: [\(products)])]
        )

        """
    }

    /// The diff of the first commit with the last.
    func diff() throws -> SnapshotDiffReport {
        let workspace = try workspace()
        let (older, newer) = try snapshots(in: workspace)
        return try workspace.diff(older: older, newer: newer)
    }

    /// What a backfill of every commit makes of each, oldest first.
    func backfill() throws -> [BackfillStep] {
        let plan = BackfillPlan(selection: .every(1), since: nil, maximumCommits: nil, rerun: false, withTools: false)
        return try workspace().backfill(plan) { _ in /* The steps come back. */ }
    }

    /// The packages the scans of the two commits say the package depends
    /// on, by the names SwiftPM gives them, without repeats.
    func dependencies() throws -> [String] {
        let workspace = try workspace()
        let (older, newer) = try snapshots(in: workspace)
        let direct = try [older, newer].flatMap { try workspace.store.report(id: $0).dependencies.direct }
        return Set(direct.map(\.identity)).sorted()
    }

    /// The scans of the first commit and the last.
    private func snapshots(in workspace: SnapshotWorkspace) throws -> (older: Int64, newer: Int64) {
        let commits = try repository.commits()
        guard let first = commits.first, let last = commits.last else {
            throw StepFailure("The repository has no commit.")
        }
        return try workspace.diffSnapshotIDs(older: first, newer: last, includeDirty: false, rescan: false)
    }

    /// The package with a store of its own.
    private func workspace() throws -> SnapshotWorkspace {
        try SnapshotWorkspace(
            packageRoot: package,
            configurationFile: nil,
            storeOverride: nil,
            build: SwiftStatsBuild(identity: "specs", label: nil),
            describer: SwiftPMPackageDescriber(),
            tools: ToolLocator { _ in nil }
        )
    }

    /// Removes the repository and the packages.
    func remove() {
        repository.remove()
    }
}
