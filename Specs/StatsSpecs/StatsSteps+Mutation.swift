import Gherkin
@testable import SwiftStatsCore

/// Mutation testing (PRD §7.9).
extension StatsSteps {
    /// Defines the steps about mutation runs.
    static func defineMutationSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define(
            "SwiftMutator gives the first commit's mutant a time limit of {float} seconds"
        ) { world, context in
            try world.keep(seconds(context), at: \.firstTimeLimit)
        }
        try registry.define(
            "SwiftMutator gives the last commit's mutant a time limit of {float} seconds"
        ) { world, context in
            try world.keep(seconds(context), at: \.lastTimeLimit)
        }
        try registry.define(
            "the tests of the last commit's mutant pass after {float} seconds"
        ) { world, context in
            try world.keep(seconds(context), at: \.lastMutantSeconds)
        }
        try registry.define("SwiftStats runs the mutations of what changed since the first commit") { world, _ in
            world.lastMutant = try world.runMutationsSinceFirstCommit()
        }
        try registry.define("the last commit's mutant {string}") { world, context in
            let verdict = verdict(try world.require(world.lastMutant))
            try expect(try verdict == text(context), "The mutant \(verdict).")
        }
    }

    /// The step's one number of seconds.
    private static func seconds(_ context: StepContext) throws -> Double {
        let text = try text(context)
        guard let seconds = Double(text) else {
            throw StepFailure("\"\(text)\" isn't a number of seconds.")
        }
        return seconds
    }

    /// How `verdict` reads after "the mutant".
    private static func verdict(_ verdict: MutationVerdict) -> String {
        verdict == .timedOut ? "timed out" : "\(verdict)"
    }
}

extension StatsWorld {
    /// What became of the last commit's mutant, tested with what changed
    /// since the first commit.
    func runMutationsSinceFirstCommit() throws -> MutationVerdict {
        let limits = MutationStory.Limits(
            first: try require(firstTimeLimit),
            last: try require(lastTimeLimit),
            lastTestSeconds: try require(lastMutantSeconds)
        )
        try expect(laterCommits.isEmpty == false, "There is no later commit to run the mutations of.")
        let commits = laterCommits
        laterCommits = []
        let first = try latestVersion()
        let story = try MutationStory(limits: limits, configuration: configurationText)
        defer { story.remove() }
        return try story.verdict(first: first, then: commits)
    }
}
