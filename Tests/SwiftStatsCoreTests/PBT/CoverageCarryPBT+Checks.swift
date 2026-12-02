//
//  CoverageCarryPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M2's shared checks for the coverage carry (design §5.1): the refusal
//  laws over a case's effects (`CarryLaws`) with the snapshot overload's
//  agreement, the same laws for each compared perturbation applied with
//  the ignored ones alone, and the carry's postconditions over a case's ignored
//  perturbations: no refusal, H's coverage carried whole under its run
//  with the date it was collected, and the fixed point, holding the carry
//  and carrying it again, with no new warning.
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
    /// starting with the date the coverage was collected; and the carry
    /// held and carried again carries, giving the same snapshot, with no
    /// new warning. Records an issue for each breach.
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
        breaches += fixedPointBreaches(carry)
        return CarryLaws.report(breaches, subject: "the carry")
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
