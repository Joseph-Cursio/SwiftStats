import Foundation
import Gherkin
@testable import SwiftStatsCore

/// How a repository's history is read (PRD §7.13).
extension StatsSteps {
    /// The one column of a table of commits by subject.
    enum SubjectColumn: String, CaseIterable {
        /// The message's first paragraph.
        case subject
    }

    /// The columns of `Given the commits, oldest first, that each change
    /// total():`.
    enum ChangeColumn: String, CaseIterable {
        /// The message's first paragraph.
        case subject
        /// The branch it was made on, merged after its last commit in a
        /// row; the main line when left out or empty.
        case branch
        /// The number of the one line of the function it changes; the whole
        /// of it when left out or empty.
        case line
        /// Another file it changes; none when left out or empty.
        case also = "also changes"
    }

    /// Defines the steps about a repository's history.
    static func defineHistorySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the commits, oldest first, that each change total():") { world, context in
            let table = try context.dataTable()
            let columns = try columns(of: table, as: ChangeColumn.self)
            let changes = try includedRows(of: table).map { row in
                try change(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            }
            try world.expectFirst(world.historyStory == nil)
            world.historyStory = try HistoryStory(changes: changes)
        }
        try registry.define("a last commit adds the file {word}") { world, context in
            try world.repositoryStory().addFile(at: WrittenBytes.data(of: text(context)))
        }
        try registry.define("a last commit adds the target {word} with the one file {word}") { world, context in
            let words = context.arguments.map(\.text)
            try world.repositoryStory().addTarget(words[0], file: WrittenBytes.data(of: words[1]))
        }
        try registry.define("the git setting {word} is {word}") { world, context in
            let words = context.arguments.map(\.text)
            try world.repositoryStory().set(words[0], to: words[1])
        }
        try defineFamilySteps(in: &registry)
        try registry.define("SwiftStats reads the history") { world, _ in
            world.history = try world.repositoryStory().history()
        }
        try defineTestChangeSteps(in: &registry)
        try registry.define("the fixes in the history are:") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: SubjectColumn.self)
            try expectEqual(
                rows: world.require(world.history).fixCommits.filter { $0.excluded == nil }.map { [$0.subject] },
                Array(table.rows.dropFirst()),
                what: "The fixes",
                header: table.header
            )
        }
        try registry.define("the repository merges by {word}") { world, context in
            try expectEqual(
                world.require(world.history).mergeStyle.rawValue,
                text(context),
                what: "The way the repository merges"
            )
        }
        try defineExportSteps(in: &registry)
        try defineFolderSteps(in: &registry)
    }

    /// Defines the steps about what the history says of `total()`.
    private static func defineFamilySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("total() has {int} changes") { world, context in
            let family = try world.require(world.history).families.first { $0.family.contains(HistoryStory.function) }
            try expectEqual(String(family?.allChanges ?? 0), text(context), what: "The number of changes")
        }
        try registry.define("total() has {int} fixes, {int} of them repeated") { world, context in
            let family = try world.require(world.history).families.first { $0.family.contains(HistoryStory.function) }
            try expectEqual(
                [family?.fixes ?? 0, family?.repeatedFixes ?? 0].map(String.init),
                context.arguments.map(\.text),
                what: "The number of fixes, then of repeated ones"
            )
        }
    }

    /// Defines the steps about functions whose tests don't keep up.
    private static func defineTestChangeSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the file {word}, with a test, isn't committed") { world, context in
            try world.repositoryStory().writeTest(at: try text(context))
        }
        try registry.define("SwiftStats looks for functions whose tests don't keep up") { world, _ in
            let signal = try world.repositoryStory().signal(.testsNotKeepingUp)
            world.laggingTests = signal
            world.leftOut = signal.leftOut
        }
        let row = "the report lists total(), with {int} changes, {int} of them with a test change"
        try registry.define(row) { world, context in
            let listed = try world.requireLaggingTests().first { $0.subject.contains(HistoryStory.function) }
            let history = listed?.history
            try expectEqual(
                [history?.changes, history?.anyTestChanges].map { $0.map(String.init) ?? "not listed" },
                context.arguments.map(\.text),
                what: "The number of changes, then of those with a test change"
            )
        }
        try registry.define("the report doesn't list total()") { world, _ in
            let listed = try world.requireLaggingTests().map(\.subject)
            try expect(listed.isEmpty, "The report lists \(listed.joined(separator: ", ")).")
        }
    }

    /// The commit a row of `Given the commits, oldest first, that each
    /// change total():` describes.
    private static func change(_ cells: [ChangeColumn: String]) throws -> HistoryStory.Change {
        let branch = cells[.branch] ?? ""
        let line = cells[.line] ?? ""
        guard line.isEmpty || Int(line).map((1...HistoryStory.lineCount).contains) == true else {
            throw StepFailure("\"line\" is a line of total(), a number from 1 to \(HistoryStory.lineCount).")
        }
        return HistoryStory.Change(
            message: WrittenBytes.data(of: cells[.subject] ?? ""),
            branch: branch.isEmpty ? nil : branch,
            line: Int(line),
            otherFile: cells[.also].flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    /// Defines the steps about commits scanned from an export (PRD §10).
    private static func defineExportSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats diffs the first commit with the last") { world, _ in
            world.diff = try world.folderStory?.diff() ?? world.repositoryStory().diff()
        }
        try registry.define("the diff's only warning is {string}") { world, context in
            let warnings = try world.require(world.diff).warnings
            try expectEqual(warnings, [try text(context)], what: "The warnings")
        }
        try registry.define("SwiftStats backfills every commit") { world, _ in
            let steps = try world.folderStory?.backfill() ?? world.repositoryStory().backfill()
            world.backfill = StatsWorld.Backfill(steps: steps)
        }
        try registry.define("the backfill scans {int} commits, and says {string}") { world, context in
            let steps = try world.require(world.backfill).steps
            let scanned = steps.filter { $0.action == .scanned }
            try expectEqual(
                [String(scanned.count), steps.compactMap(\.note).joined(separator: "; ")],
                context.arguments.map(\.text),
                what: "How many it scans, then what it says"
            )
        }
    }

    /// Defines the steps about a package that depends on one in a folder
    /// near it (PRD §10).
    private static func defineFolderSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the package {word} depends on {word}, in the repository {word}") { world, context in
            let words = context.arguments.map(\.text)
            try world.expectFirst(world.folderStory == nil)
            world.folderStory = try FolderStory(package: words[0], dependingOn: words[1], repository: words.last ?? "")
        }
        try registry.define("the only function the diff adds is {word}") { world, context in
            let added = try world.require(world.diff).families.filter { $0.statuses.contains(.added) }.map(\.key)
            let expected = try text(context)
            try expect(added.count == 1 && added.allSatisfy { $0.contains(expected) }, "The diff adds \(added).")
        }
        try registry.define("both scans say the package depends on {word}") { world, context in
            _ = try world.require(world.backfill)
            let found = try world.require(world.folderStory).dependencies()
            try expectEqual(found, [try text(context)], what: "The packages it depends on")
        }
    }
}

extension StatsWorld {
    /// The scenario's repository.
    func repositoryStory() throws -> HistoryStory {
        guard let historyStory else {
            throw StepFailure(
                "No repository yet: \"Given the commits, oldest first, that each change total():\" comes first."
            )
        }
        return historyStory
    }
}

extension StatsWorld {
    /// The functions the report lists as those whose tests don't keep up;
    /// the scenario fails when it leaves the list out.
    func requireLaggingTests() throws -> [SignalItem] {
        let signal = try require(laggingTests)
        if let reason = signal.leftOut {
            throw StepFailure("The report leaves the list out: \(reason)")
        }
        return signal.members
    }
}
