import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package as a git repository whose first commit is scanned
/// with `--mutation`, and whose last one is scanned with `--mutation --since`
/// the first. A stand-in for SwiftMutator tests one mutant of each commit. It
/// takes the time limit `--timeout` gives, or else the scenario's for that
/// commit, and says that a mutant whose tests take longer timed out and that
/// any other survived. With `--resume` it adds a session that tests the mutant
/// again to the results file.
struct MutationStory {
    /// What SwiftMutator's own time limits are, and what they stop, in
    /// seconds.
    struct Limits {
        /// The first commit's limit.
        let first: Double
        /// The last commit's.
        let last: Double
        /// How long the tests of the last commit's mutant take.
        let lastTestSeconds: Double
    }

    /// The file holding the time limit SwiftMutator takes when it is given
    /// none.
    private static let limitName = "limit"
    /// The file holding how long the mutant's tests take.
    private static let secondsName = "seconds"
    /// How long the tests of the first commit's mutant take, in seconds.
    private static let firstTestSeconds = 1.0

    /// The stand-ins, and the repository.
    private let mutator: StoryMutator
    /// The time limits.
    private let limits: Limits

    /// A new repository, whose commits' mutants have `limits` and whose
    /// `.swiftstats.yml` is `configuration` (nil for none).
    init(limits: Limits, configuration: String?) throws {
        self.limits = limits
        mutator = try StoryMutator(
            script: """
            limit "$@"
            [ -n "$limit" ] || limit="$(cat "$here/\(Self.limitName)")"
            session=2
            if [ -z "$file" ]; then
                session=1
                started
            fi
            add $session 1 "$(cat "$here/\(Self.secondsName)")" finished
            """,
            building: ":",
            configuration: configuration
        )
    }

    /// Commits `first` and scans every mutant of it, then commits `later` in
    /// turn and scans what changed since: what became of the last one's
    /// mutant.
    func verdict(first: CloneStory.Version, then later: [CloneStory.Version]) throws -> MutationVerdict {
        try mutator.repository.commit(first, day: 0)
        let base = try scanned(first, .full, testing: Self.firstTestSeconds, under: limits.first, since: nil)
        for (index, version) in later.enumerated() {
            try mutator.repository.commit(version, day: index + 1)
        }
        let commit = base.info.git.commit
        let last = try scanned(
            later.last ?? first,
            .since("HEAD~\(later.count)"),
            testing: limits.lastTestSeconds,
            under: limits.last,
            since: commit
        )
        guard let mutant = last.report.mutation?.mutants.first(where: { $0.carried == false }) else {
            throw StepFailure("SwiftMutator tested no mutant of the last commit.")
        }
        return mutant.verdict
    }

    /// Removes the repository and the stand-ins.
    func remove() {
        mutator.repository.remove()
    }

    /// Scans the package, whose files are `version`'s, asking for the
    /// mutation run `request` of a mutant whose tests take `seconds` when
    /// SwiftMutator's own limit is `limit`, with what changed since `commit`
    /// when there is one; it fails unless SwiftMutator ran.
    private func scanned(
        _ version: CloneStory.Version,
        _ request: MutationRequest,
        testing seconds: Double,
        under limit: Double,
        since commit: String?
    ) throws -> ScannedSnapshot {
        let paths = Array(version.files.keys)
        try mutator.giveResults(of: .init(paths: paths, since: commit))
        try mutator.give(Self.limitName, "\(limit)")
        try mutator.give(Self.secondsName, "\(seconds)")
        let snapshot = try mutator.scan(paths, request)
        try StoryMutator.ran(snapshot)
        return snapshot
    }
}
