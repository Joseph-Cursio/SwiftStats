//
//  MutationSession+Timeouts.swift
//  SwiftStatsCore
//
//  A `--since` run's timeouts, tested again under its base's time limit
//  (issue 64). SwiftMutator works its default limit out from each run's own
//  tests, so a branch's mutants can be judged under a shorter limit than the
//  ones carried from the base. Tests that ended in time end the same under a
//  longer limit, so only the run's timeouts can differ. When it has any, and
//  the settings give no limit, SwiftMutator resumes the run's results file
//  under the base's limit, which tests those again, with what it tests
//  again on any resume (build errors, and mutants that share a place), and
//  keeps every other result. The record names the file, the longer limit
//  and the first run's kept results before that starts, so an interruption
//  leaves a run a resume continues. When the second run fails, there or in
//  that resume, the first one's results stand, and the merge counts their
//  timeouts in a note (`MutationMerge`). A resume that couldn't run
//  SwiftMutator, or read or keep what it left, stays pending instead.
//

import Foundation

extension MutationSession {
    /// The limit to test the timeouts of the run that ended as `outcome`
    /// again under: its base's, when the run tested under a shorter one of
    /// SwiftMutator's own and has a timeout; nil when there is nothing to
    /// test again.
    private func limitForTimeouts(of outcome: Outcome) -> Double? {
        guard outcome.exit.state == .ran, job.settings?.timeout == nil, let results = outcome.results,
              let limit = job.base?.timeLimit.map({ min($0, MutationOptions.longestTimeout) }),
              let own = results.facts.timeoutSeconds, own < limit,
              results.mutants.contains(where: { $0.verdict == .timedOut }) else {
            return nil
        }
        return limit
    }

    /// `outcome`, what the run `pending` records left in `file`, or what
    /// testing its timeouts again with `command`, under the base's longer
    /// time limit, left there instead.
    func retestingTimeouts(
        after outcome: Outcome,
        of pending: PendingMutationRun,
        in file: URL?,
        with command: MutationCommand
    ) -> Outcome {
        guard let limit = limitForTimeouts(of: outcome), let file, let kept = outcome.resultsFile,
              let path = MutationResume.path(of: file, inside: command.copy.work) else {
            return outcome
        }
        let longer = pending.naming(resultsFile: path)
            .running(pending.command + MutationCommand.timeLimit(limit))
            .retesting(PendingMutationRun.Kept(outcome, in: kept))
        guard let again = try? resuming(longer, file: file, with: command), again.exit.state == .ran else {
            return outcome
        }
        return replacing(outcome, with: again)
    }

    /// `again`, what testing the timeouts of the run that ended as `first`
    /// again left, with the first run's kept folder removed, since its
    /// lines are in the second's file too.
    func replacing(_ first: Outcome, with again: Outcome) -> Outcome {
        if let kept = first.resultsFile, kept != again.resultsFile {
            try? FileClone.remove(job.root.appendingPathComponent(kept).deletingLastPathComponent())
        }
        return again.continuing(first)
    }

    /// What resuming `pending` left, which ended as `outcome`: when it was
    /// testing a finished run's timeouts again, that run's results with
    /// the new ones, or alone when it failed; nil when it wasn't, or when
    /// the finished run's results no longer read.
    func retested(_ pending: PendingMutationRun, endingAs outcome: Outcome) -> Outcome? {
        guard let kept = pending.first, let first = try? self.outcome(keptAs: kept, of: pending) else {
            return nil
        }
        return outcome.exit.state == .ran ? replacing(first, with: outcome) : first
    }

    /// What resuming `pending`'s results file `file` with `command` left.
    private func resuming(
        _ pending: PendingMutationRun,
        file: URL,
        with command: MutationCommand
    ) throws(MutationFailure) -> Outcome {
        try pending.write(in: directory)
        let before = command.runFolders
        let finished = try command.run(pending.command + ["--resume", file.path])
        let found = try command.resumedResultsFile(output: finished.output, resuming: file, before: before)
        return try judged(finished, file: found, command: command, warmBuild: nil)
    }
}

extension MutationSession.Outcome {
    /// The outcome of a run that continued the one that ended as `first`,
    /// with the time of both and the first one's build.
    func continuing(_ first: Self) -> Self {
        Self(
            exit: exit,
            results: results,
            suspects: suspects,
            resultsFile: resultsFile,
            fixedFiles: fixedFiles,
            warmBuildMilliseconds: first.warmBuildMilliseconds,
            mutatorMilliseconds: first.mutatorMilliseconds + mutatorMilliseconds,
            warnings: warnings,
            changes: changes
        )
    }
}
