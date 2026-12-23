import Foundation
@testable import SwiftStatsCore
import Testing

/// The resume of a scan stopped while it tested a finished `--since` run's
/// timeouts again under its base's time limit (issue 64). The record names
/// the first run's kept results, so they stand when the resume fails, as
/// they do when the scan isn't stopped.
@Suite("Mutation since retest resume")
struct MutationSinceRetestResumeTests {
    /// What the resume left.
    private struct Resumed {
        /// The merged results; nil when the collector failed.
        let mutation: MutationReport?
        /// The collector's status.
        let status: CollectorRunInfo?
        /// The arguments of the last `swift-mutator run`.
        let arguments: [String]
        /// Whether a run is left for a resume.
        let pending: Bool
        /// How many kept runs' folders there are.
        let kept: Int
        /// Whether the run's copy is still there.
        let copy: Bool

        /// How many of the run's own mutants have `verdict`.
        func count(_ verdict: MutationVerdict) -> Int? {
            mutation?.mutants.count { $0.carried == false && $0.verdict == verdict }
        }
    }

    /// The base's time limit, longer than the run's own of 20 seconds.
    private static let limit = "28.69"

    /// Leaves `harness` as a scan killed while it tested the timeouts again
    /// does: the finished run's results in the kept copy and in `runs/`,
    /// and a record of the second run naming both.
    private static func stop(_ harness: SinceHarness) throws {
        var full = try SinceHarness.scenario("full")
        full.results = MutationSinceTimeoutTests.limited(full.results, to: limit, workers: 4)
        _ = try harness.scan("main", acting: full, request: .full, in: harness.workspace)
        // An abort is what keeps the copy; its results are all there.
        var since = try MutationSinceTimeoutTests.since(timingOut: true, resumedUnder: limit)
        since.status = MutationExit.abortedStatus
        _ = try harness.scan("since", acting: since, request: .since("main"), in: harness.workspace)

        let directory = MutationDirectory(lookingIn: harness.root)
        let pending = try #require(try PendingMutationRun.read(in: directory))
        let results = directory.work.appendingPathComponent(try #require(pending.resultsFile))
        let first = directory.runs.appendingPathComponent("first")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: results, to: first.appendingPathComponent("results.jsonl"))
        let kept = PendingMutationRun.Kept(
            resultsFile: ".swiftstats/mutation/runs/first/results.jsonl",
            reason: nil,
            warnings: [],
            selection: []
        )
        let longer = pending.running(pending.command + MutationCommand.timeLimit(28.69))
        try longer.retesting(kept).write(in: directory)
    }

    /// Stops a scan as `stop` does, and resumes it, acting out the retest,
    /// which ends with `status`.
    private static func resume(endingWith status: Int32) throws -> Resumed {
        let harness = try SinceHarness()
        defer { harness.remove() }
        try stop(harness)
        var resuming = try MutationSinceTimeoutTests.since(timingOut: true, resumedUnder: limit)
        resuming.results = nil
        if status != 0 {
            resuming.appended = nil
        }
        resuming.resumeStatus = status

        let (snapshot, _) = try harness.scan("since", acting: resuming, request: .resume, in: harness.workspace)

        let directory = MutationDirectory(lookingIn: harness.root)
        return Resumed(
            mutation: snapshot.report.mutation,
            status: snapshot.info.collectors.first { $0.name == MutationAdapter.name },
            arguments: harness.fake.calls(of: "swift-mutator").last { $0.first == "run" } ?? [],
            pending: try PendingMutationRun.read(in: directory) != nil,
            kept: try FileManager.default.contentsOfDirectory(atPath: directory.runs.path).count,
            copy: FileManager.default.fileExists(atPath: directory.work.path)
        )
    }

    @Test(
        "when the resume fails, the finished run's results stand, with a note, and nothing is left to resume",
        arguments: [MutationExit.abortedStatus, MutationExit.resumeRefusedStatus]
    )
    func failed(status: Int32) throws {
        let resumed = try Self.resume(endingWith: status)

        #expect(resumed.arguments.suffix(4).prefix(3) == ["--timeout", Self.limit, "--resume"])
        #expect(resumed.status?.state == .ran)
        #expect(resumed.status?.reason?.contains("1 timeout came from a run with a shorter time limit") == true)
        #expect(resumed.count(.timedOut) == 1)
        #expect(resumed.mutation?.complete == true)
        #expect(resumed.mutation?.files.contains { $0.disposition == .tested } == true)
        #expect(resumed.pending == false && resumed.copy == false)
        #expect(resumed.kept == 2)
    }

    @Test("when the resume tests the timeouts, its results replace the finished run's")
    func succeeded() throws {
        let resumed = try Self.resume(endingWith: 0)

        #expect(resumed.status?.state == .ran)
        #expect(resumed.count(.timedOut) == 0)
        #expect(resumed.mutation?.runs.last?.timeoutSeconds == 28.69)
        #expect(resumed.pending == false && resumed.copy == false)
        #expect(resumed.kept == 2)
    }
}
