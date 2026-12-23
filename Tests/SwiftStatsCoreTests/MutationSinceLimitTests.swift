import Foundation
@testable import SwiftStatsCore
import Testing

/// The time limits of merged results (issue 64). SwiftMutator's default
/// comes from each run's own tests, so the runs merged can have different
/// ones. A `--since` run's timeouts are tested again under the longest limit
/// its base's results had (`MutationSinceTimeoutTests`). Results merged can
/// still hold a timeout under a shorter limit than another run's, such as
/// one carried from the base; those are counted in a note, and no other
/// verdict is, since tests that ended in time end the same under a longer
/// limit.
@Suite("Mutation since time limit")
struct MutationSinceLimitTests {
    /// A run: its time limit and workers, and the outcome of each mutant.
    struct Run: Sendable {
        /// The limit its header records, in seconds.
        let limit: Int
        /// Its workers.
        var workers = 1
        /// Its mutants' outcomes.
        var outcomes: [String] = []
    }

    /// Two runs merged, and the note expected.
    struct Merge: CustomTestStringConvertible, Sendable {
        /// What it shows.
        let testDescription: String
        /// The base's run.
        let base: Run
        /// The `--since` run.
        let since: Run
        /// The note about timeouts; nil when there is none.
        let note: String?
    }

    /// The file the `--since` run tests; the base tests another.
    private static let changed = "Sources/Core/Bounds.swift"
    /// The file the base's run tests.
    private static let unchanged = "Sources/Extras/Scale.swift"
    /// How the note ends.
    private static let noteEnd = " might not time out under the longer one; a full scan --mutation judges every "
        + "mutant under one limit"

    /// The merges of runs under the same limit and under different ones.
    static let merges = [
        Merge(
            testDescription: "timeouts carried from a shorter limit",
            base: Run(limit: 20, outcomes: ["timeout", "failed", "timeout"]),
            since: Run(limit: 30, outcomes: ["timeout"]),
            note: "2 timeouts came from a run with a shorter time limit than another's here, so they" + noteEnd
        ),
        Merge(
            testDescription: "a new timeout under a shorter limit",
            base: Run(limit: 30, outcomes: ["timeout", "timeout"]),
            since: Run(limit: 20, outcomes: ["timeout"]),
            note: "1 timeout came from a run with a shorter time limit than another's here, so it" + noteEnd
        ),
        Merge(
            testDescription: "timeouts under one limit",
            base: Run(limit: 20, outcomes: ["timeout"]),
            since: Run(limit: 20, outcomes: ["timeout"]),
            note: nil
        ),
        Merge(
            testDescription: "every other verdict under a shorter limit",
            base: Run(limit: 20, outcomes: ["failed", "passed", "runtimeError", "buildError"]),
            since: Run(limit: 30, outcomes: ["timeout"]),
            note: nil
        ),
        Merge(
            testDescription: "a longer limit nothing was tested under",
            base: Run(limit: 20, outcomes: ["timeout"]),
            since: Run(limit: 30, workers: 0),
            note: nil
        )
    ]

    /// What `run`, testing `path` of the files `tree`, left.
    private static func results(_ run: Run, of path: String, tree: [String: String]) throws -> MutationResults {
        let mutants = run.outcomes.enumerated().map { index, outcome in
            ResultsLines.mutant(.init(path: path, line: index + 1, outcome: outcome, fileSHA256: tree[path]))
        }
        let header = ResultsLines.header(.init(
            discovered: mutants.count,
            tree: tree,
            workers: run.workers,
            timeoutSeconds: run.limit
        ))
        return try ResultsLines.results([header] + mutants + [ResultsLines.end(.init())])
    }

    /// `since` merged onto `base`, and what is merged as the base of
    /// another run.
    private static func merged(_ base: Run, _ since: Run) throws -> (merged: MutationMerge.Merged, next: MutationBase) {
        let (harness, recorded) = try MutationMergeTests.base()
        defer { harness.remove() }
        let tree = MutationMergeTests.tree(of: recorded)
        let full = try harness.report(results(base, of: unchanged, tree: tree), suspects: .unjudged)
        let results = try results(since, of: changed, tree: tree)
        let run = MutationMapper.run(
            results,
            ordinal: 0,
            resultsFile: ".swiftstats/mutation/runs/since/results.jsonl",
            git: SnapshotHarness.git(commit: "c2"),
            suspects: .unjudged
        )
        let merged = MutationMerge(
            base: MutationBase(revision: "main", commit: MutationMergeTests.commit, report: full, options: []),
            mapper: harness.mapper,
            changes: MutationChanges(selection: [], tree: [:])
        )
        .merged(results: results, run: run, suspects: .unjudged)
        return (merged, MutationBase(revision: "c2", commit: "c2", report: merged.report, options: []))
    }

    @Test("a base of runs under different limits gives the longest one that tested anything")
    func longestLimit() throws {
        let shorterLast = try Self.merged(Run(limit: 30, outcomes: ["failed"]), Run(limit: 20, outcomes: ["failed"]))
        let longerLast = try Self.merged(Run(limit: 20, outcomes: ["failed"]), Run(limit: 30, outcomes: ["failed"]))
        let untested = try Self.merged(Run(limit: 20, outcomes: ["failed"]), Run(limit: 30, workers: 0))

        #expect(shorterLast.next.report.runs.map(\.timeoutSeconds) == [30, 20])
        #expect(shorterLast.next.timeLimit == 30)
        #expect(longerLast.next.timeLimit == 30)
        #expect(untested.next.timeLimit == 20)
    }

    @Test(
        """
        a merge notes how many timeouts were judged under a shorter limit than another of its runs had, and no \
        other verdict
        """,
        arguments: merges
    )
    func note(merge: Merge) throws {
        let merged = try Self.merged(merge.base, merge.since).merged

        #expect(merged.report.mutants.count == merge.base.outcomes.count + merge.since.outcomes.count)
        #expect(merged.notes.filter { $0.contains("time limit") } == [merge.note].compactMap(\.self))
    }
}
