import Gherkin
@testable import SwiftStatsCore

/// The package `swiftstats` is run on in a terminal: its commits, branches
/// and tools.
extension StatsSteps {
    /// The columns of `Given the package's commits:`.
    private enum PackageCommitColumn: String, CaseIterable {
        /// Whole days after the first commit.
        case day
        /// Its message.
        case subject
        /// The functions it adds a line to, with commas between them.
        case adds = "adds a line to"
        /// Those whose last such line it rewrites.
        case rewrites = "rewrites that line in"
        /// Those it takes that line out of.
        case removes = "takes that line out of"
    }

    /// Defines the steps about the package.
    static func definePackageStorySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the package's commits:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: PackageCommitColumn.self)
            let story = try world.requirePackageStory()
            for row in try includedRows(of: table) {
                let cells = Dictionary(uniqueKeysWithValues: zip(columns, row))
                guard let day = Int(cells[.day] ?? ""), let subject = cells[.subject], subject.isEmpty == false else {
                    throw StepFailure("A commit needs a day, a whole number, and a subject: \(row).")
                }
                let edits = PackageStory.Edits(
                    adding: names(cells[.adds]),
                    rewriting: names(cells[.rewrites]),
                    removing: names(cells[.removes])
                )
                try story.commit(edits, world, day: day, subject: subject)
            }
        }
        try registry.define("the files are committed on day {int} as {string}") { world, context in
            guard let day = Int(context.arguments[0].text) else {
                throw StepFailure("\"\(context.arguments[0].text)\" is no day.")
            }
            try world.requirePackageStory().commit(world, day: day, subject: context.arguments[1].text)
        }
        try registry.define("the branch {word} is checked out") { world, context in
            try world.requirePackageStory().checkOut(try text(context), world)
        }
        try registry.define("the branch {word} is merged into main on day {int}") { world, context in
            guard let day = Int(context.arguments[1].text) else {
                throw StepFailure("\"\(context.arguments[1].text)\" is no day.")
            }
            try world.requirePackageStory().merge(context.arguments[0].text, world, day: day)
        }
        try registry.define("the file {word} is changed to:") { world, context in
            let text = try context.docString().content + "\n"
            try world.requirePackageStory().change(context.arguments[0].text, to: text, world)
        }
        try registry.define("SwiftLint {word} is on the PATH") { world, context in
            try world.requirePackageStory().writeSwiftLint(version: try text(context), at: nil)
        }
        try registry.define("SwiftLint {word} is at {word} in the package") { world, context in
            let words = context.arguments.map(\.text)
            try world.requirePackageStory().writeSwiftLint(version: words[0], at: words[1])
        }
    }

    /// The names in `cell`, with commas between them.
    private static func names(_ cell: String?) -> [String] {
        (cell ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

extension StatsWorld {
    /// The scenario's package, made when a step first needs it.
    func requirePackageStory() throws -> PackageStory {
        if let packageStory {
            return packageStory
        }
        let story = try PackageStory()
        packageStory = story
        return story
    }
}
