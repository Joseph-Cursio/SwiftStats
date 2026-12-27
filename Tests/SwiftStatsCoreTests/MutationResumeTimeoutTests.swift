import Foundation
@testable import SwiftStatsCore
import Testing

/// A resumed full run's timeouts, tested again when a session judged them
/// under a shorter time limit than another's (issue 146). SwiftMutator works
/// its default limit out from each session's own tests, and its resume
/// keeps a timeout of a shorter one. SwiftStats then resumes the results
/// once more under the longest limit, as it does for a `--since` run
/// (`MutationSinceTimeoutTests`), and an interruption of that leaves a run a
/// resume continues, as one of the run itself does.
@Suite("Mutation resume timeouts")
struct MutationResumeTimeoutTests {
    /// An interrupted run and its resume: each session's time limit and
    /// what became of its own mutant.
    struct Sessions: CustomTestStringConvertible, Sendable {
        /// What it shows.
        let testDescription: String
        /// The first session's limit, in seconds; nil when not recorded.
        var limit: Int? = 20
        /// What became of its mutant.
        var outcome = "timeout"
        /// The second session's limit.
        var resumedLimit: Int? = 30
        /// What became of its mutant.
        var resumedOutcome = "failed"
        /// The limit the timeouts are tested again under; nil when they
        /// aren't.
        var again: String?

        /// How many mutants time out in the end.
        var timeouts: Int {
            again == nil ? [outcome, resumedOutcome].count { $0 == "timeout" } : 0
        }
    }

    /// The first session's mutant.
    private static let first = MutantKey(
        path: MutationRunHarness.sourcePath,
        operatorID: "RelationalBoundary",
        line: 3,
        column: 9,
        occurrence: 0
    )
    /// The line of the second session's.
    private static let secondLine = 4
    /// The timeout under 20 seconds, whose resume had 30.
    private static let shorter = Sessions(testDescription: "a timeout before a longer limit", again: "30")
    /// The note when it isn't tested again.
    private static let note = "1 timeout came from a session with a shorter time limit than another's of its run, so "
        + "it might not time out under the longer one; a full scan --mutation judges every mutant under one limit"

    /// The sessions tested again, and those not.
    static let sessions = [
        shorter,
        Sessions(
            testDescription: "a timeout after a longer limit",
            limit: 30,
            outcome: "failed",
            resumedLimit: 20,
            resumedOutcome: "timeout",
            again: "30"
        ),
        Sessions(testDescription: "a timeout of a session that records no limit", limit: nil, again: "30"),
        Sessions(testDescription: "a timeout when no session records a limit", limit: nil, resumedLimit: nil),
        Sessions(testDescription: "a timeout under the same limit", resumedLimit: 20),
        Sessions(testDescription: "a timeout under the longest limit", outcome: "failed", resumedOutcome: "timeout"),
        Sessions(testDescription: "a survivor under a shorter limit", outcome: "passed")
    ]

    /// The lines of session `number`, whose limit is `limit` and whose
    /// mutant, on `line`, became `outcome`, ended by `reason`.
    private static func session(_ number: Int, limit: Int?, line: Int, outcome: String, reason: String) -> String {
        let hash = ContentHash.sha256(Data(MutationRunHarness.source.utf8))
        return [
            ResultsLines.header(.init(session: number, discovered: 2, timeoutSeconds: limit)),
            ResultsLines.mutant(.init(
                line: line,
                outcome: outcome,
                endedBy: outcome == "timeout" ? "timedOut" : "exited",
                session: number,
                fileSHA256: hash
            )),
            ResultsLines.end(.init(session: number, reason: reason))
        ]
        .map { $0 + "\n" }.joined()
    }

    /// The interrupted run of `sessions`.
    private static func interrupted(_ sessions: Sessions) -> FakeMutator.Scenario {
        var scenario = FakeMutator.Scenario(report: "{}")
        scenario.results = session(
            1,
            limit: sessions.limit,
            line: first.line,
            outcome: sessions.outcome,
            reason: "interrupted"
        )
        scenario.signal = SIGTERM
        return scenario
    }

    /// The resume of the interrupted run of `sessions`.
    private static func resuming(_ sessions: Sessions) -> FakeMutator.Scenario {
        var scenario = FakeMutator.Scenario(report: "{}")
        scenario.appended = session(
            2,
            limit: sessions.resumedLimit,
            line: secondLine,
            outcome: sessions.resumedOutcome,
            reason: "finished"
        )
        return scenario
    }

    /// A harness holding the interrupted run of `sessions`, whose tools then
    /// act out its resume and, when that is resumed under a limit, a third
    /// session. Its mutant survives when `retest` is nil; otherwise it ends
    /// so, having written only that it tests the timeout again.
    private static func interrupted(_ sessions: Sessions, retest: String?) throws -> MutationRunHarness {
        let harness = try MutationRunHarness(interrupted(sessions))
        _ = harness.run()
        var scenario = resuming(sessions)
        let limit = sessions.again.flatMap(Int.init)
        if retest == nil {
            let line = sessions.outcome == "timeout" ? first.line : secondLine
            scenario.retested = session(3, limit: limit, line: line, outcome: "passed", reason: "finished")
        } else {
            scenario.retested = [
                ResultsLines.header(.init(session: 3, discovered: 2, timeoutSeconds: limit)),
                ResultsLines.retired(session: 3, keys: [first])
            ]
            .map { $0 + "\n" }.joined()
        }
        scenario.retest = retest
        try harness.fake.act(scenario)
        return harness
    }

    /// The resume of a run killed while it tested the timeout again, which
    /// tests it and ends, or ends with the status `ending` alone.
    private static func finishing(ending: String?) -> FakeMutator.Scenario {
        var scenario = FakeMutator.Scenario(report: "{}")
        scenario.retest = ending
        scenario.retested = ending == nil
            ? session(4, limit: 30, line: first.line, outcome: "passed", reason: "finished")
            : nil
        return scenario
    }

    /// The arguments of each `swift-mutator run` after the first scan's,
    /// without its configuration.
    private static func resumes(_ harness: MutationRunHarness) -> [[String]] {
        harness.fake.calls(of: "swift-mutator").filter { $0.first == "run" }.dropFirst().map { call in
            Array(call.drop { $0 != "--skip-update-check" }.dropFirst())
        }
    }

    /// The verdict of the first session's mutant in `run`'s results.
    private static func verdict(_ run: MutationRun) -> MutationVerdict? {
        run.results?.mutants.first { $0.key == first }?.verdict
    }

    /// How many kept runs' folders `harness`'s package has.
    private static func kept(_ harness: MutationRunHarness) throws -> Int {
        try FileManager.default.contentsOfDirectory(
            atPath: harness.directory.appendingPathComponent("runs").path
        ).count
    }

    @Test(
        "a resumed run's timeouts under a shorter limit than its longest are tested again under that one",
        arguments: sessions
    )
    func testedAgain(sessions: Sessions) throws {
        let harness = try Self.interrupted(sessions, retest: nil)
        defer { harness.remove() }

        let run = harness.run(.resume)

        let resumes = Self.resumes(harness)
        #expect(resumes.first?.first == "--resume")
        #expect(resumes.dropFirst().map { $0.prefix(3) } == [sessions.again.map { ["--timeout", $0, "--resume"] }]
            .compactMap(\.self))
        #expect(run.status.state == .ran)
        #expect(run.results?.mutants.count { $0.verdict == .timedOut } == sessions.timeouts)
        #expect(run.results?.mutants.count == 2)
        #expect(run.status.reason == nil)
        #expect(harness.pending == nil)
        #expect(FileClone.exists(harness.directory.appendingPathComponent("work")) == false)
        #expect(try Self.kept(harness) == 1)
    }

    @Test("the pending run names a full run's results and the longer limit before its timeouts are tested again")
    func recordedFirst() throws {
        let harness = try Self.interrupted(Self.shorter, retest: nil)
        defer { harness.remove() }

        _ = harness.run(.resume)

        let record = try #require(harness.fake.pendingAtRun)
        let pending = try JSONDecoder().decode(PendingMutationRun.self, from: Data(record.utf8))
        #expect(pending.mode == .full && pending.base == nil)
        #expect(pending.command.suffix(2) == ["--timeout", "30"])
        #expect(pending.resultsFile == MutationResumeTests.resultsPath(harness))
        #expect(pending.first?.resultsFile.hasPrefix(".swiftstats/mutation/runs/") == true)
    }

    @Test("when testing the timeouts again fails, the resumed run's results stand, with a note")
    func failedAgain() throws {
        let harness = try Self.interrupted(Self.shorter, retest: "5")
        defer { harness.remove() }

        let run = harness.run(.resume)

        #expect(Self.resumes(harness).count == 2)
        #expect(run.status.state == .ran)
        #expect(run.status.reason == Self.note)
        #expect(Self.verdict(run) == .timedOut)
        #expect(run.results?.complete == true)
        #expect(harness.pending == nil)
        #expect(try Self.kept(harness) == 1)
    }

    @Test("a limit the settings give is the only one a resumed run is given")
    func configuredLimit() throws {
        let harness = try MutationRunHarness(Self.interrupted(Self.shorter))
        defer { harness.remove() }
        let settings = CollectorSettings(enabled: true, path: harness.fake.mutator.path, timeout: 20)
        _ = harness.run(settings: settings)
        try harness.fake.act(Self.resuming(Self.shorter))

        let run = harness.run(.resume, settings: settings)

        #expect(Self.resumes(harness).map { $0.prefix(3) } == [["--timeout", "20", "--resume"]])
        #expect(run.status.state == .ran)
        #expect(Self.verdict(run) == .timedOut)
    }

    @Test(
        """
        a scan killed while it tests the timeouts again leaves a run a resume continues: the new results when it \
        tests them, and when it fails too, the finished run's, with a note
        """,
        arguments: [nil, "5"]
    )
    func interruptedAgain(resumeEnding: String?) async throws {
        let harness = try Self.interrupted(Self.shorter, retest: "KILL")
        defer { harness.remove() }
        let root = harness.package.root.path
        let tools = harness.fake.directory.path

        await #expect(processExitsWith: .signal(SIGKILL)) { [root = root as String, tools = tools as String] in
            let fake = FakeMutator(directory: URL(fileURLWithPath: tools))
            _ = MutationAdapter.run(MutationJob(
                request: .resume,
                base: nil,
                mutator: fake.mutator,
                swift: fake.swift,
                root: URL(fileURLWithPath: root),
                git: .outsideGit,
                scanned: [MutationRunHarness.sourcePath: ContentHash.sha256(Data(MutationRunHarness.source.utf8))],
                ignoring: [],
                settings: CollectorSettings(enabled: true, path: fake.mutator.path)
            ))
        }
        let left = harness.pending
        try harness.fake.act(Self.finishing(ending: resumeEnding))
        let run = harness.run(.resume)

        #expect(left?.first != nil && left?.command.suffix(2) == ["--timeout", "30"])
        let last = Self.resumes(harness)
        #expect(last.count == 3 && last.last?.prefix(3) == ["--timeout", "30", "--resume"])
        #expect(run.status.state == .ran)
        #expect(run.status.reason == (resumeEnding == nil ? nil : Self.note))
        #expect(Self.verdict(run) == (resumeEnding == nil ? .survived : .timedOut))
        #expect(run.results?.complete == true)
        #expect(harness.pending == nil)
        #expect(FileClone.exists(harness.directory.appendingPathComponent("work")) == false)
        #expect(try Self.kept(harness) == 1)
    }
}
