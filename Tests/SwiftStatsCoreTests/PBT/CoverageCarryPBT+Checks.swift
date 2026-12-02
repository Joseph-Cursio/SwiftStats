//
//  CoverageCarryPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M2's shared checks for the coverage carry (design §5.1): the refusal
//  laws over a case's effects (`CarryLaws`) with the snapshot overload's
//  agreement, the same laws for each compared perturbation applied with
//  the ignored ones alone, and the carry's postconditions over a case's ignored
//  perturbations: no refusal, H's coverage carried whole under its run
//  with the date it was collected, the warnings mapping it gave kept
//  beside S's own, with one notice when S's own coverage run was asked
//  for and failed or was skipped (`CoverageCarry`'s header: "the warnings
//  mapping it gave come with it"; "a rescan whose run was asked for and
//  failed or was skipped ... says so in a warning"), and the fixed point,
//  holding the carry and carrying it again, with no new warning.
//

@testable import SwiftStatsCore

extension CoverageCarryPBT {
    /// What the carry gave for H and S perturbed by a case's ignored
    /// perturbations.
    struct Carry {
        /// H and S so perturbed.
        let perturbed: CoverageCarryBase.Perturbed
        /// The refusal of H onto S.
        let reason: String?
        /// H carried onto S.
        let carried: ScannedSnapshot
        /// The carry, held as the store reads it back.
        let reheld: HeldCoverage?
        /// The refusal of that onto S.
        let reheldReason: String?
        /// That carried onto S.
        let recarried: ScannedSnapshot?
    }

    /// The reasons a coverage run is skipped for when nobody asked for it:
    /// a plain scan's (`CoverageAdapter.notRequestedReason`, "why a scan
    /// that didn't ask for coverage skipped it") and a backfill's without
    /// tools (`SnapshotWorkspace.backfillToolSkipReason`, "why a backfill
    /// without tools skips the external collectors").
    static let unaskedReasons: Set<String> = [
        CoverageAdapter.notRequestedReason, SnapshotWorkspace.backfillToolSkipReason
    ]

    /// Whether `reason`, the pure overload's refusal for `input` applied to
    /// `base`, and `snapshotReason`, the snapshot overload's, keep the
    /// refusal laws over `input`'s effects and agree; records an issue for
    /// each breach.
    static func checkRefusal(
        _ input: CoverageCarryCase,
        base: CoverageCarryBase,
        reason: String?,
        snapshotReason: String?
    ) -> Bool {
        var breaches = CarryLaws.breaches(reason: reason, effects: input.effects(in: base))
        if snapshotReason != reason {
            let given = (String(describing: snapshotReason), String(describing: reason))
            breaches.append("gave \(given.0) by the snapshot, \(given.1) by git and records")
        }
        return CarryLaws.report(breaches, subject: "the refusal of \(input.testDescription)")
    }

    /// Whether each of `alone`, the case of a compared perturbation and the
    /// ignored ones of its case, with the refusal that gave, on `base`,
    /// keeps the refusal laws over that case's effects; records an issue
    /// for each breach.
    static func checkAlone(_ alone: [(CoverageCarryCase, String?)], base: CoverageCarryBase) -> Bool {
        let breaches = alone.flatMap { input, reason in
            CarryLaws.breaches(reason: reason, effects: input.effects(in: base)).map { breach in
                "\(breach), given \(input.testDescription)"
            }
        }
        return CarryLaws.report(breaches, subject: "the refusal of one compared perturbation")
    }

    /// Whether `carry` keeps the carry's postconditions: no refusal; H's
    /// coverage carried whole; the carried run H's own, `ran`, its reason
    /// starting with the date the coverage was collected; the carry's
    /// warnings S's own, H's and the notice, if any, each once; one notice
    /// saying how S's own coverage run ended when it was asked for and
    /// failed or was skipped, and none otherwise; and the carry held and
    /// carried again carries, giving the same snapshot, with no new
    /// warning. Records an issue for each breach.
    static func checkCarry(_ carry: Carry) -> Bool {
        let held = carry.perturbed.held
        var breaches = CarryLaws.breaches(reason: carry.reason, effects: [])
        if carry.carried.report.coverage != held.coverage.report {
            breaches.append("carried coverage other than H's, whole")
        }
        let run = carry.carried.info.collectors.first { $0.name == CoverageAdapter.name }
        let collected = CollectorRunInfo.carriedPrefix + held.coverage.collectedAt
        let isHeldRun = run.map { run in
            run.state == .ran && run.reason?.hasPrefix(collected) == true && run.identity == held.run.identity
                && run.version == held.run.version && run.options == held.run.options
                && run.durationMilliseconds == held.run.durationMilliseconds
        } ?? false
        if isHeldRun == false {
            let date = held.coverage.collectedAt
            breaches.append("recorded the run \(String(describing: run)), not H's carried from \(date)")
        }
        breaches += warningBreaches(carry)
        breaches += fixedPointBreaches(carry)
        return CarryLaws.report(breaches, subject: "the carry")
    }

    /// How `carry`'s warnings differ from S's own, H's and one notice of
    /// S's own coverage run, when it was asked for and failed or was
    /// skipped, each once: a warning of H's left out, a notice given though
    /// none is due or saying another ending, or a warning listed twice or
    /// from nowhere.
    static func warningBreaches(_ carry: Carry) -> [String] {
        let held = carry.perturbed.held.warnings
        let warnings = carry.carried.report.warnings
        var breaches: [String] = []
        if held.allSatisfy(warnings.contains) == false {
            breaches.append("left out warnings mapping H's coverage gave: \(held.map(\.message))")
        }
        let own = carry.perturbed.scan.info.collectors.first { $0.name == CoverageAdapter.name }
        let ended = askedEnding(of: own)
        let notices = warnings.filter { $0.message.contains(CoverageCarry.ownRunLead) }
        let said = ended.map { ended in notices.allSatisfy { $0.message.contains(CoverageCarry.ownRunLead + ended) } }
        if notices.count != (ended == nil ? 0 : 1) || said == false {
            let asked = ended ?? "wasn't asked for"
            breaches.append("gave the notices \(notices.map(\.message)) of S's own coverage run, which \(asked)")
        }
        let expected = Set(carry.perturbed.scan.report.warnings + held + notices)
        if Set(warnings) != expected || warnings.count != expected.count {
            breaches.append("gave the warnings \(warnings.map(\.message)), not S's, H's and the notice, each once")
        }
        return breaches
    }

    /// How S's own coverage `run` ended, as a notice says it, when it was
    /// asked for and didn't run: "failed (" or "was skipped ("; nil when
    /// it ran, isn't there, or wasn't asked for: skipped for one of
    /// `unaskedReasons`.
    static func askedEnding(of run: CollectorRunInfo?) -> String? {
        switch run?.state {
        case .failed:
            return "failed ("

        case .skipped where unaskedReasons.contains(run?.reason ?? "") == false:
            return "was skipped ("

        case .ran, .skipped, nil:
            return nil
        }
    }

    /// How holding `carry`'s carry and carrying it again breaks the fixed
    /// point: it isn't held, it is refused, it differs, or it adds a warning.
    static func fixedPointBreaches(_ carry: Carry) -> [String] {
        guard carry.reheld != nil else {
            return ["holds no coverage once carried"]
        }
        if let reason = carry.reheldReason {
            return ["refuses its own carry: \(reason)"]
        }
        guard let again = carry.recarried, again != carry.carried else {
            return []
        }
        guard again.report.warnings == carry.carried.report.warnings else {
            let added = again.report.warnings.filter { carry.carried.report.warnings.contains($0) == false }
            return ["adds warnings when carried again: \(added.map(\.message))"]
        }
        return ["gives another snapshot when carried again"]
    }
}
