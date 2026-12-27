//
//  MutationTimeLimits.swift
//  SwiftStatsCore
//
//  The timeouts judged under a shorter time limit than other results
//  beside them (issues 64 and 146). SwiftMutator works its default limit
//  out from each session's own tests, so a run and its base, and a run and
//  its resume, can have different ones. Tests that ended in time end the
//  same under a longer limit, so only a timeout could differ. The mutation
//  step tests those again (`MutationSession+Timeouts`); what is left is
//  counted in a note: a run whose second session failed, and timeouts
//  carried from a base. A timeout whose session records no limit, or whose
//  session can't be told, is taken for one under a shorter limit, as
//  SwiftMutator takes it when it resumes under a given one: nothing shows
//  it had the longest. The store keeps a run's longest limit alone, so a
//  base's sessions aren't told apart.
//

/// Which timeouts had a shorter time limit than another result, and the
/// notes on them.
enum MutationTimeLimits {
    /// The timeouts of `results` whose session had a shorter time limit
    /// than `limit`, or none that is known.
    static func timeouts(of results: MutationResults, under limit: Double) -> [RecordedMutant] {
        results.mutants.filter { mutant in
            mutant.verdict == .timedOut
                && (mutant.session.flatMap { results.sessionLimits[$0] }.map { $0 < limit } ?? true)
        }
    }

    /// The note on the timeouts of `results`, a full run's, that a session
    /// judged under a shorter limit than another's; none when there is none.
    static func notes(on results: MutationResults) -> [String] {
        guard let longest = results.facts.timeoutSeconds else {
            return []
        }
        return notes(timeouts(of: results, under: longest).count, from: "a session", than: "another's of its run")
    }

    /// The note on the timeouts of the merged `report`, whose own run left
    /// `results` (nil when it wrote no results file), that were judged
    /// under a shorter limit than another of its runs had, its own run's by
    /// session; none when there is none.
    static func notes(on report: MutationReport, fresh results: MutationResults?) -> [String] {
        let limits = report.runs.filter { $0.workers > 0 }.compactMap { run in
            run.timeoutSeconds.map { (run: run, seconds: $0) }
        }
        guard let longest = limits.map(\.seconds).max() else {
            return []
        }
        let shorter = Set(limits.filter { $0.seconds < longest }.map(\.run.ordinal))
        let carried = report.mutants.count { $0.carried && $0.verdict == .timedOut && shorter.contains($0.run) }
        let fresh = results.map { timeouts(of: $0, under: longest).count } ?? 0
        return notes(carried + fresh, from: "a run", than: "another's here")
    }

    /// The note that `count` timeouts came from `source`, whose limit was
    /// shorter than `other`; none when `count` is 0.
    private static func notes(_ count: Int, from source: String, than other: String) -> [String] {
        guard count > 0 else {
            return []
        }
        return [
            "\(count) timeout\(count == 1 ? "" : "s") came from \(source) with a shorter time limit than \(other), so "
                + "\(count == 1 ? "it" : "they") might not time out under the longer one; a full scan --mutation "
                + "judges every mutant under one limit"
        ]
    }
}
