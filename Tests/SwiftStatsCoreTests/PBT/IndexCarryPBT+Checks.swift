//
//  IndexCarryPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M2's shared checks for the index carry (design §5.1): the refusal laws
//  over a case's effects (`CarryLaws`) with the snapshot overload's
//  agreement, the same laws for each compared perturbation applied with
//  the ignored ones alone, and the carry's postconditions over a case's
//  ignored perturbations: no refusal; H's build, index and dead-code
//  blocks, its type-check totals and its `swiftc` findings carried whole,
//  S's other findings kept; each of H's three runs carried in the state it
//  ended in with the date the results were collected, and the report's
//  statuses theirs and S's others, sorted by name as a scan sorts them
//  (the header: a carried group "keeps each collector's original identity,
//  version, options, duration and state"); the warnings
//  describing them kept, with one notice when S's own build was asked for
//  and failed or was skipped (`IndexCarry`'s header: "a rescan whose build
//  was asked for and failed or was skipped says so in a warning"); and the
//  fixed point, holding the carry and carrying it again, with no new
//  warning.
//

@testable import SwiftStatsCore

extension IndexCarryPBT {
    /// What the carry gave for H and S perturbed by a case's ignored
    /// perturbations.
    struct Carry {
        /// H and S so perturbed.
        let perturbed: IndexCarryBase.Perturbed
        /// The refusal of H onto S.
        let reason: String?
        /// H carried onto S.
        let carried: ScannedSnapshot
        /// The carry, held as the store reads it back.
        let reheld: HeldIndex?
        /// The refusal of that onto S.
        let reheldReason: String?
        /// That carried onto S.
        let recarried: ScannedSnapshot?
    }

    /// The reasons a build is skipped for when nobody asked for it: a plain
    /// scan's (`BuildAdapter.notRequestedReason`, "why a scan that didn't
    /// ask for the T1 group skipped each of its collectors") and a
    /// backfill's without tools (`SnapshotWorkspace.backfillToolSkipReason`,
    /// "why a backfill without tools skips the external collectors").
    static let unaskedReasons: Set<String> = [BuildAdapter.notRequestedReason, SnapshotWorkspace.backfillToolSkipReason]

    /// Whether `reason`, the pure overload's refusal for `input` applied to
    /// `base`, and `snapshotReason`, the snapshot overload's, keep the
    /// refusal laws over `input`'s effects and agree; records an issue for
    /// each breach.
    static func checkRefusal(
        _ input: IndexCarryCase,
        base: IndexCarryBase,
        reason: String?,
        snapshotReason: String?
    ) -> Bool {
        var breaches = CarryLaws.breaches(reason: reason, effects: input.effects(in: base))
        if snapshotReason != reason {
            let given = (String(describing: snapshotReason), String(describing: reason))
            breaches.append("gave \(given.0) by the snapshot, \(given.1) by git, records, types and files")
        }
        return CarryLaws.report(breaches, subject: "the refusal of \(input.testDescription)")
    }

    /// Whether each of `alone`, the case of a compared perturbation and the
    /// ignored ones of its case, with the refusal that gave, on `base`,
    /// keeps the refusal laws over that case's effects; records an issue
    /// for each breach.
    static func checkAlone(_ alone: [(IndexCarryCase, String?)], base: IndexCarryBase) -> Bool {
        let breaches = alone.flatMap { input, reason in
            CarryLaws.breaches(reason: reason, effects: input.effects(in: base)).map { breach in
                "\(breach), given \(input.testDescription)"
            }
        }
        return CarryLaws.report(breaches, subject: "the refusal of one compared perturbation")
    }

    /// Whether `carry` keeps the carry's postconditions: no refusal; H's
    /// three blocks, type-check totals and `swiftc` findings carried whole
    /// and S's other findings kept; each of H's runs carried in the state
    /// it ended in, its reason starting with the date the results were
    /// collected, its identity, version, options and duration H's, and the
    /// report's statuses S's with those three the carried runs'; H's
    /// warnings among the carry's, with one notice saying how S's own
    /// build ended when it was asked for and failed or was skipped, and
    /// none otherwise; and the carry held and carried again carries, giving
    /// the same snapshot, with no new warning. Records an issue for each
    /// breach.
    static func checkCarry(_ carry: Carry) -> Bool {
        let held = carry.perturbed.held
        let report = carry.carried.report
        var breaches = CarryLaws.breaches(reason: carry.reason, effects: [])
        if report.build != held.buildReport || report.index != held.index || report.deadCode != held.deadCode {
            breaches.append("carried blocks other than H's, whole")
        }
        let totals = IndexCarryBase.totals(of: report)
        if totals != held.typeCheckTotals {
            breaches.append("carried the type-check totals \(totals.milliseconds), not H's \(held.typeCheckTotals)")
        }
        let isSwiftc = { (finding: Finding) in finding.tool == WarningReader.tool }
        let others = { (findings: [Finding]) in findings.filter { isSwiftc($0) == false } }
        let scanned = carry.perturbed.scan.report.findings
        if report.findings.filter(isSwiftc) != held.findings || others(report.findings) != others(scanned) {
            breaches.append("carried findings other than H's `swiftc` findings and S's others")
        }
        breaches += runBreaches(carry)
        breaches += statusBreaches(carry)
        if held.warnings.allSatisfy(report.warnings.contains) == false {
            breaches.append("left out warnings describing H's results: \(held.warnings.map(\.message))")
        }
        let ended = askedEnding(of: carry.perturbed.scan.info.collectors.first { $0.name == BuildAdapter.name })
        let notices = report.warnings.filter { $0.message.contains(BuildAdapter.ownRunLead) }
        let said = ended.map { ended in notices.allSatisfy { $0.message.contains(BuildAdapter.ownRunLead + ended) } }
        if notices.count != (ended == nil ? 0 : 1) || said == false {
            let asked = ended ?? "wasn't asked for"
            breaches.append("gave the notices \(notices.map(\.message)) of S's own build, which \(asked)")
        }
        breaches += fixedPointBreaches(carry)
        return CarryLaws.report(breaches, subject: "the carry")
    }

    /// The carry of `perturbed` whose carried snapshot is `carried`: held,
    /// refused or not, carried again.
    static func carry(of perturbed: IndexCarryBase.Perturbed, carried: ScannedSnapshot) -> Carry {
        let reheld = IndexCarryBase.hold(carried, collectedAt: perturbed.held.collectedAt)
        return Carry(
            perturbed: perturbed,
            reason: IndexCarry.refusal(of: perturbed.held, onto: perturbed.scan),
            carried: carried,
            reheld: reheld,
            reheldReason: reheld.flatMap { IndexCarry.refusal(of: $0, onto: perturbed.scan) },
            recarried: reheld.map { IndexCarry.carried($0, onto: perturbed.scan) }
        )
    }

    /// How `carry`'s carried runs differ from H's: each of H's three runs
    /// must be there, in the state it ended in, its reason starting with
    /// the date the results were collected, with H's identity, version,
    /// options and duration.
    static func runBreaches(_ carry: Carry) -> [String] {
        let held = carry.perturbed.held
        let collected = CollectorRunInfo.carriedPrefix + held.collectedAt
        return held.runs.compactMap { old in
            let run = carry.carried.info.collectors.first { $0.name == old.name }
            let isHeldRun = run.map { run in
                run.state == old.state && run.reason?.hasPrefix(collected) == true && run.identity == old.identity
                    && run.version == old.version && run.options == old.options
                    && run.durationMilliseconds == old.durationMilliseconds
            } ?? false
            return isHeldRun ? nil : "recorded the run \(String(describing: run)), not H's carried from \(collected)"
        }
    }

    /// How `carry`'s report statuses differ from S's own with each of the
    /// carried runs' in place of S's of that collector, sorted by name.
    static func statusBreaches(_ carry: Carry) -> [String] {
        let carried = carry.carried.info.collectors.filter { IndexCarry.names.contains($0.name) }.map(\.status)
        let own = carry.perturbed.scan.report.collectors.filter { IndexCarry.names.contains($0.name) == false }
        let expected = (own + carried).sorted { $0.name < $1.name }
        let statuses = carry.carried.report.collectors
        guard statuses != expected else {
            return []
        }
        return ["listed the statuses \(statuses.map(\.name)), not S's with the carried runs' \(carried)"]
    }

    /// How S's own build `run` ended, as a notice says it, when it was
    /// asked for and didn't run: "failed (" or "was skipped ("; nil when it
    /// ran, isn't there, or wasn't asked for: skipped for one of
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
