import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository whose `scan --mutation` is
/// interrupted once SwiftMutator has tested the first of its two mutants, and
/// is then resumed. The stand-in for SwiftMutator takes the time limit
/// `--timeout` gives, or else the scenario's for that run. Resumed without a
/// limit it tests the second mutant, whose tests take a second; resumed with
/// one it tests the first again.
struct ResumeStory {
    /// What the scenario says of the run and its resume.
    struct Limits {
        /// The interrupted run's time limit, in seconds.
        var interrupted: Double?
        /// Its resume's.
        var resume: Double?
        /// How long the tests of the first mutant take.
        var testSeconds: Double?
        /// Whether SwiftMutator fails when it tests that mutant again.
        var failsAgain = false
    }

    /// What the resumed scan reports.
    struct Outcome {
        /// What became of the mutant tested before the interruption.
        let verdict: MutationVerdict
        /// The note on the run; nil for none.
        let note: String?
    }

    /// The line of the mutant tested before the interruption.
    private static let firstLine = 1
    /// The line of the one the resume tests.
    private static let secondLine = 2

    /// The stand-ins, and the repository.
    private let mutator: StoryMutator

    /// A new repository, whose runs go as `limits` say, and whose
    /// `.swiftstats.yml` is `configuration` (nil for none).
    init(limits: Limits, configuration: String?) throws {
        guard let interrupted = limits.interrupted, let resume = limits.resume, let seconds = limits.testSeconds else {
            throw StepFailure("The scenario must say both runs' time limits and how long the tests take.")
        }
        mutator = try StoryMutator(
            script: """
            limit "$@"
            if [ -z "$file" ]; then
                started
                [ -n "$limit" ] || limit=\(interrupted)
                add 1 \(Self.firstLine) \(seconds) interrupted
                kill -INT $$
            elif [ -n "$limit" ] && [ -f "$here/resumed" ]; then
                \(limits.failsAgain ? "exit 1" : ":")
                add 3 \(Self.firstLine) \(seconds) finished
            else
                [ -n "$limit" ] || limit=\(resume)
                touch "$here/resumed"
                add 2 \(Self.secondLine) 1 finished
            fi
            """,
            building: ":",
            configuration: configuration
        )
    }

    /// Commits `version`, scans it, which is interrupted, and resumes that.
    func resumed(_ version: CloneStory.Version) throws -> Outcome {
        try mutator.repository.commit(version, day: 0)
        let paths = Array(version.files.keys)
        try mutator.giveResults(of: .init(paths: paths, mutants: Self.secondLine))
        let interrupted = try StoryMutator.status(of: mutator.scan(paths, .full))
        try expect(interrupted.state == .failed, "The first run wasn't interrupted.")
        let snapshot = try mutator.scan(paths, .resume)
        let status = try StoryMutator.ran(snapshot)
        guard let mutant = snapshot.report.mutation?.mutants.first(where: { $0.line == Self.firstLine }) else {
            throw StepFailure("The results lack the mutant tested before the interruption.")
        }
        return Outcome(verdict: mutant.verdict, note: status.reason)
    }

    /// Removes the repository and the stand-ins.
    func remove() {
        mutator.repository.remove()
    }
}
