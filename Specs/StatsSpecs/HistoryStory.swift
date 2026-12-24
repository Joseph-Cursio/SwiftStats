import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository whose commits each change one
/// function, `total()`.
struct HistoryStory {
    /// The function's file.
    private static let path = "Sources/Lib/Total.swift"
    /// How a scenario writes the function.
    static let function = "total()"

    /// The repository.
    private let repository: StoryRepository
    /// How many commits changed the function: the day of the next one.
    private let changes: Int

    /// A repository with a commit for each of `messages`, oldest first.
    init(messages: [Data]) throws {
        repository = try StoryRepository()
        changes = messages.count
        for (day, message) in messages.enumerated() {
            let source = "func \(Self.function) -> Int { \(day) }\n"
            try repository.commit(source, at: Self.path, message: message, day: day)
        }
    }

    /// Commits a file at `path`, whose bytes needn't be UTF-8.
    func addFile(at path: Data) throws {
        try repository.commitFile(at: path, day: changes)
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

    /// Removes the repository.
    func remove() {
        repository.remove()
    }
}
