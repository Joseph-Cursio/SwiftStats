//
//  MutationCarryPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M2's shared checks for the mutation carry (design §5.1): the refusal
//  laws over a case's effects (`CarryLaws`) with the snapshot overload's
//  agreement, the same laws for each compared perturbation applied with
//  the ignored ones alone, and the carry's postconditions over a case's
//  ignored perturbations: no refusal, H's results carried whole under its
//  run with the date they were collected and with the warnings describing
//  them, one notice when S's own run was asked for and failed or was
//  skipped (`MutationCarry`'s header: "a rescan whose run was asked for and
//  failed or was skipped says so in a warning"), and the fixed point,
//  holding the carry and carrying it again, with no new warning.
//

@testable import SwiftStatsCore

extension MutationCarryPBT {
    /// What the carry gave for H and S perturbed by a case's ignored
    /// perturbations.
    struct Carry {
        /// H and S so perturbed.
        let perturbed: MutationCarryBase.Perturbed
        /// The refusal of H onto S.
        let reason: String?
        /// H carried onto S.
        let carried: ScannedSnapshot
        /// The carry, held as the store reads it back.
        let reheld: HeldMutation?
        /// The refusal of that onto S.
        let reheldReason: String?
        /// That carried onto S.
        let recarried: ScannedSnapshot?
    }

    /// The reasons a SwiftMutator run is skipped for when nobody asked for
    /// it: a plain scan's (`MutationAdapter.notRequestedReason`, "why a scan
    /// that didn't ask for mutation testing skipped it") and a backfill's
    /// without tools (`SnapshotWorkspace.backfillToolSkipReason`, "why a
    /// backfill without tools skips the external collectors").
    static let unaskedReasons: Set<String> = [
        MutationAdapter.notRequestedReason, SnapshotWorkspace.backfillToolSkipReason
    ]

    /// Whether `reason`, the pure overload's refusal for `input` applied to
    /// `base`, and `snapshotReason`, the snapshot overload's, keep the
    /// refusal laws over `input`'s effects and agree; records an issue for
    /// each breach.
    static func checkRefusal(
        _ input: MutationCarryCase,
        base: MutationCarryBase,
        reason: String?,
        snapshotReason: String?
    ) -> Bool {
        var breaches = CarryLaws.breaches(reason: reason, effects: input.effects(in: base))
        if snapshotReason != reason {
            let given = (String(describing: snapshotReason), String(describing: reason))
            breaches.append("gave \(given.0) by the snapshot, \(given.1) by git, records and files")
        }
        return CarryLaws.report(breaches, subject: "the refusal of \(input.testDescription)")
    }

    /// Whether each of `alone`, the case of a compared perturbation and the
    /// ignored ones of its case, with the refusal that gave, on `base`,
    /// keeps the refusal laws over that case's effects; records an issue
    /// for each breach.
    static func checkAlone(_ alone: [(MutationCarryCase, String?)], base: MutationCarryBase) -> Bool {
        let breaches = alone.flatMap { input, reason in
            CarryLaws.breaches(reason: reason, effects: input.effects(in: base)).map { breach in
                "\(breach), given \(input.testDescription)"
            }
        }
        return CarryLaws.report(breaches, subject: "the refusal of one compared perturbation")
    }

    /// Whether `carry` keeps the carry's postconditions: no refusal; H's
    /// results carried whole; the carried run H's own, `ran`, its reason
    /// starting with the date the results were collected; H's warnings
    /// among the carry's, with one notice saying how S's own run ended
    /// when it was asked for and failed or was skipped, and none
    /// otherwise; and the carry held and carried again carries, giving the
    /// same snapshot, with no new warning. Records an issue for each
    /// breach.
    static func checkCarry(_ carry: Carry) -> Bool {
        let held = carry.perturbed.held
        var breaches = CarryLaws.breaches(reason: carry.reason, effects: [])
        if carry.carried.report.mutation != held.results.report {
            breaches.append("carried results other than H's, whole")
        }
        let run = carry.carried.info.collectors.first { $0.name == MutationAdapter.name }
        let collected = CollectorRunInfo.carriedPrefix + held.results.collectedAt
        let isHeldRun = run.map { run in
            run.state == .ran && run.reason?.hasPrefix(collected) == true && run.identity == held.run.identity
                && run.version == held.run.version && run.options == held.run.options
                && run.durationMilliseconds == held.run.durationMilliseconds
        } ?? false
        if isHeldRun == false {
            let date = held.results.collectedAt
            breaches.append("recorded the run \(String(describing: run)), not H's carried from \(date)")
        }
        let warnings = carry.carried.report.warnings
        if held.warnings.allSatisfy(warnings.contains) == false {
            breaches.append("left out warnings describing H's results: \(held.warnings.map(\.message))")
        }
        let ended = askedEnding(of: carry.perturbed.scan.info.collectors.first { $0.name == MutationAdapter.name })
        let notices = warnings.filter { $0.message.contains(MutationCarry.ownRunLead) }
        let said = ended.map { ended in notices.allSatisfy { $0.message.contains(MutationCarry.ownRunLead + ended) } }
        if notices.count != (ended == nil ? 0 : 1) || said == false {
            let asked = ended ?? "wasn't asked for"
            breaches.append("gave the notices \(notices.map(\.message)) of S's own run, which \(asked)")
        }
        breaches += fixedPointBreaches(carry)
        return CarryLaws.report(breaches, subject: "the carry")
    }

    /// How S's own SwiftMutator run `run` ended, as a notice says it, when
    /// it was asked for and didn't run: "failed (" or "was skipped ("; nil
    /// when it ran, isn't there, or wasn't asked for: skipped for one of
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
            return ["holds no results once carried"]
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
