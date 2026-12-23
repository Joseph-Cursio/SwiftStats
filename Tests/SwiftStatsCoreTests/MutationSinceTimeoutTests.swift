import Foundation
@testable import SwiftStatsCore
import Testing

/// A `--since` run's timeouts, tested again under its base's time limit
/// (issue 64). SwiftMutator's default limit comes from each run's own tests,
/// so a branch's run can have a shorter one than the base's. The run keeps
/// its own limit; when that is shorter and a mutant timed out, SwiftMutator
/// resumes the run's results under the base's limit, which tests only the
/// timeouts again. A run with no timeout, or with a limit no shorter, is run
/// once, as is one whose limit the settings give.
@Suite("Mutation since timeouts")
struct MutationSinceTimeoutTests {
    /// What a scan did.
    private struct Scanned {
        /// The arguments of each `swift-mutator run` the `--since` scan
        /// made, after its configuration.
        let runs: [[String]]
        /// The merged results.
        let mutation: MutationReport
        /// The collector's reason.
        let reason: String
        /// Whether a run is left for a resume.
        let pending: Bool
        /// How many kept runs' folders there are.
        let kept: Int
        /// `pending.json` as the last run found it.
        let pendingAtRun: String
        /// The base's commit.
        let commit: String

        /// The verdict of the mutant the tests time out.
        var verdict: MutationVerdict? {
            mutation.mutants.first { mutant in
                mutant.carried == false && mutant.path == path && mutant.line == 5 && mutant.column == 18
            }?.verdict
        }
    }

    /// The file whose mutant times out.
    private static let path = "Sources/Core/Bounds.swift"
    /// Which of the recorded run's lines is that mutant's.
    private static let timedOutLine = 2
    /// The time limit as the recordings write it.
    private static let recordedLimit = #""timeoutSeconds":20,"#
    /// The words of the note about timeouts under a shorter limit.
    private static let note = "shorter time limit"

    /// `text`, whose header gives the time limit `limit` and `workers`.
    static func limited(_ text: String?, to limit: String, workers: Int) -> String? {
        text?.replacingOccurrences(of: recordedLimit, with: #""timeoutSeconds":\#(limit),"#)
            .replacingOccurrences(of: #""workers":4}"#, with: #""workers":\#(workers)}"#)
    }

    /// The recorded `since` run, one mutant of which timed out when
    /// `timingOut`, under the limit of 20 seconds, and whose resume tests
    /// that mutant again under `limit`: it survives.
    static func since(timingOut: Bool, resumedUnder limit: String) throws -> FakeMutator.Scenario {
        var scenario = try SinceHarness.scenario("since")
        var lines = (scenario.results ?? "").split(separator: "\n").map(String.init)
        let second = { (line: String) in line.replacingOccurrences(of: #""session":1"#, with: #""session":2"#) }
        let header = limited(lines[0], to: limit, workers: 1) ?? ""
        let end = (lines.last ?? "").replacingOccurrences(of: #""recorded":29"#, with: #""recorded":1"#)
        scenario.appended = [header, lines[timedOutLine], end].map { second($0) + "\n" }.joined()
        if timingOut {
            lines[timedOutLine] = lines[timedOutLine]
                .replacingOccurrences(of: #""outcome":"passed""#, with: #""outcome":"timeout""#)
                .replacingOccurrences(of: #""endedBy":"exited""#, with: #""endedBy":"timedOut""#)
        }
        scenario.results = lines.map { $0 + "\n" }.joined()
        return scenario
    }

    /// Scans `main`, whose run had the time limit `limit` and `workers`
    /// workers, then the branch, acting out `since`, both under `settings`.
    private static func scan(
        base limit: String,
        workers: Int,
        since: FakeMutator.Scenario,
        settings: String
    ) throws -> Scanned {
        let harness = try SinceHarness()
        defer { harness.remove() }
        var full = try SinceHarness.scenario("full")
        full.results = limited(full.results, to: limit, workers: workers)
        let workspace = try harness.workspace(adding: settings)
        _ = try harness.scan("main", acting: full, request: .full, in: workspace)
        let before = harness.runs()
        let (snapshot, _) = try harness.scan("since", acting: since, request: .since("main"), in: workspace)
        let calls = harness.fake.calls(of: "swift-mutator").filter { $0.first == "run" }.dropFirst(before)
        let directory = MutationDirectory(lookingIn: harness.root)
        return Scanned(
            runs: calls.map { Array($0.drop { $0 != "--skip-update-check" }.dropFirst()) },
            mutation: try #require(snapshot.report.mutation),
            reason: snapshot.info.collectors.first { $0.name == MutationAdapter.name }?.reason ?? "",
            pending: try PendingMutationRun.read(in: directory) != nil,
            kept: try FileManager.default.contentsOfDirectory(atPath: directory.runs.path).count,
            pendingAtRun: harness.fake.pendingAtRun ?? "",
            commit: harness.mainCommit
        )
    }

    @Test("a timeout under a shorter limit than the base's is tested again under the base's, and nothing else is")
    func testedAgain() throws {
        let since = try Self.since(timingOut: true, resumedUnder: "28.69")
        let scanned = try Self.scan(base: "28.69", workers: 4, since: since, settings: "")

        #expect(scanned.runs.count == 2)
        #expect(scanned.runs.first == ["--since", scanned.commit])
        let again = try #require(scanned.runs.last)
        #expect(again.dropLast() == ["--since", scanned.commit, "--timeout", "28.69", "--resume"])
        #expect(again.last?.hasSuffix("/results.jsonl") == true)
        #expect(scanned.verdict == .survived)
        #expect(scanned.mutation.complete)
        #expect(scanned.mutation.mutants.count { $0.carried == false } == 29)
        #expect(scanned.mutation.runs.last?.sessions == 2)
        // The second session had one mutant to test, so one worker.
        #expect(scanned.mutation.runs.last?.workers == 4)
        #expect(scanned.mutation.runs.last?.timeoutSeconds == 28.69)
        #expect(scanned.reason.contains(Self.note) == false)
        // The base's run and the branch's, not the branch's first session.
        #expect(scanned.kept == 2)
        #expect(scanned.pending == false)
    }

    @Test("the pending run names the results and the longer limit before the timeouts are tested again")
    func recordedFirst() throws {
        let since = try Self.since(timingOut: true, resumedUnder: "28.69")
        let scanned = try Self.scan(base: "28.69", workers: 4, since: since, settings: "")

        let pending = try JSONDecoder().decode(PendingMutationRun.self, from: Data(scanned.pendingAtRun.utf8))
        #expect(pending.command.suffix(2) == ["--timeout", "28.69"])
        #expect(pending.resultsFile?.hasSuffix("/results.jsonl") == true)
        #expect(pending.first?.resultsFile.hasPrefix(".swiftstats/mutation/runs/") == true)
    }

    @Test("when testing the timeouts again fails, the first results stand, with a note")
    func failedAgain() throws {
        var since = try Self.since(timingOut: true, resumedUnder: "28.69")
        since.appended = nil
        since.resumeStatus = MutationExit.resumeRefusedStatus
        let scanned = try Self.scan(base: "28.69", workers: 4, since: since, settings: "")

        #expect(scanned.runs.count == 2)
        #expect(scanned.verdict == .timedOut)
        #expect(scanned.mutation.mutants.count { $0.carried == false } == 29)
        #expect(scanned.reason.contains("1 timeout came from a run with a \(Self.note)"))
        #expect(scanned.kept == 2)
        #expect(scanned.pending == false)
    }

    @Test("a run with no timeout is run once, under SwiftMutator's own limit")
    func noTimeout() throws {
        let since = try Self.since(timingOut: false, resumedUnder: "28.69")
        let scanned = try Self.scan(base: "28.69", workers: 4, since: since, settings: "")

        #expect(scanned.runs == [["--since", scanned.commit]])
        #expect(scanned.mutation.runs.last?.timeoutSeconds == 20)
    }

    @Test(
        "the limit given is at most the longest SwiftMutator takes, a day",
        arguments: [("86400", "86400"), ("90000", "86400")]
    )
    func longestLimit(base: String, given: String) throws {
        let since = try Self.since(timingOut: true, resumedUnder: given)
        let scanned = try Self.scan(base: base, workers: 4, since: since, settings: "")

        #expect(scanned.runs.last?.contains(given) == true)
        #expect(scanned.runs.count == 2)
    }

    @Test(
        "a timeout under a limit no shorter than any that tested the base's mutants is not tested again",
        arguments: [("20", 4), ("12.5", 4), ("28.69", 0)]
    )
    func longEnough(limit: String, workers: Int) throws {
        let since = try Self.since(timingOut: true, resumedUnder: "28.69")
        let scanned = try Self.scan(base: limit, workers: workers, since: since, settings: "")

        #expect(scanned.runs == [["--since", scanned.commit]])
        #expect(scanned.verdict == .timedOut)
    }

    @Test("a limit the settings give is the only one the run is given")
    func configuredLimit() throws {
        let since = try Self.since(timingOut: true, resumedUnder: "28.69")
        let settings = "    options:\n      timeout: 20\n"
        let scanned = try Self.scan(base: "28.69", workers: 4, since: since, settings: settings)

        #expect(scanned.runs == [["--timeout", "20", "--since", scanned.commit]])
    }
}
