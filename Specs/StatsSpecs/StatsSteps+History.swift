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

    /// Defines the steps about a repository's history.
    static func defineHistorySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the commits, oldest first, that each change total():") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: SubjectColumn.self)
            let messages = try includedRows(of: table).map { WrittenBytes.data(of: $0[0]) }
            try world.expectFirst(world.historyStory == nil)
            world.historyStory = try HistoryStory(messages: messages)
        }
        try registry.define("a last commit adds the file {word}") { world, context in
            try world.repositoryStory().addFile(at: WrittenBytes.data(of: text(context)))
        }
        try registry.define("the git setting {word} is {word}") { world, context in
            let words = context.arguments.map(\.text)
            try world.repositoryStory().set(words[0], to: words[1])
        }
        try registry.define("SwiftStats reads the history") { world, _ in
            world.history = try world.repositoryStory().history()
        }
        try registry.define("total() has {int} changes") { world, context in
            let family = try world.require(world.history).families.first { $0.family.contains(HistoryStory.function) }
            try expectEqual(String(family?.allChanges ?? 0), text(context), what: "The number of changes")
        }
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
