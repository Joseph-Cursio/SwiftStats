import Gherkin
@testable import SwiftStatsCore

/// Which snapshot stands for the working tree (PRD §6.2).
extension StatsSteps {
    /// Defines the steps about changes to the working tree.
    static func defineWorkingTreeSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define(
            "SwiftStats scans the package, and the file {word} is written after that"
        ) { world, context in
            world.report = try world.reportAfterWriting(text(context))
        }
        try registry.define("the report shows that scan") { world, _ in
            try expect(world.require(world.report) == .shown, "The report asks for a new scan.")
        }
        try registry.define("the report asks for a new scan") { world, _ in
            try expect(world.require(world.report) == .outOfDate, "The report shows the scan.")
        }
    }
}

extension StatsWorld {
    /// What the report makes of a scan of the scenario's files, submodules
    /// included, once the file at `path` was written.
    func reportAfterWriting(_ path: String) throws -> WorkingTreeStory.Report {
        let version = try latestVersion()
        let story = try WorkingTreeStory()
        defer { story.remove() }
        return try story.report(of: version, submodules: copyContents.submodules, writing: path)
    }
}
