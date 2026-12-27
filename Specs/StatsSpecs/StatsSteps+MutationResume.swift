import Gherkin
@testable import SwiftStatsCore

/// An interrupted mutation run and its resume (PRD §7.9).
extension StatsSteps {
    /// Defines the steps about resumed mutation runs.
    static func defineMutationResumeSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define(
            "SwiftMutator gives the interrupted run a time limit of {float} seconds"
        ) { world, context in
            try world.keep(seconds(context), at: \.resumeLimits.interrupted)
        }
        try registry.define("SwiftMutator gives its resume a time limit of {float} seconds") { world, context in
            try world.keep(seconds(context), at: \.resumeLimits.resume)
        }
        try registry.define(
            "the tests of the mutant tested before the interruption pass after {float} seconds"
        ) { world, context in
            try world.keep(seconds(context), at: \.resumeLimits.testSeconds)
        }
        try registry.define("SwiftMutator fails when it tests that mutant again") { world, _ in
            try world.expectFirst(world.resumeLimits.failsAgain == false)
            world.resumeLimits.failsAgain = true
        }
        try registry.define("SwiftStats resumes the interrupted mutation run") { world, _ in
            let version = try world.latestVersion()
            let story = try ResumeStory(limits: world.resumeLimits, configuration: world.configurationText)
            defer { story.remove() }
            world.resumedRun = try story.resumed(version)
        }
        try registry.define("the mutant tested before the interruption {string}") { world, context in
            let verdict = verdict(try world.require(world.resumedRun).verdict)
            try expect(try verdict == text(context), "The mutant \(verdict).")
        }
        try registry.define("the mutation run has the note {string}") { world, context in
            let note = try world.require(world.resumedRun).note
            try expect(try note == text(context), "The note is \(note.map { "\"\($0)\"" } ?? "missing").")
        }
        try registry.define("the mutation run has no note") { world, _ in
            let note = try world.require(world.resumedRun).note
            try expect(note == nil, "The note is \"\(note ?? "")\".")
        }
    }
}
