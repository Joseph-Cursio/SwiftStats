//
//  Comparability.swift
//  SwiftStatsCore
//
//  Which collectors' results two snapshots can compare (PRD §6.6): those
//  SwiftStats' own code reads or maps also need SwiftStats' build to
//  match, and the index and the dead code (M7) need the T1 build's too.
//  Two different snapshots compare a collector only when both its build
//  identities are known and equal (§6.2). Within one stored snapshot, a
//  run is the same build as itself, so it compares even when its identity
//  is unknown; the caller says when both sides are one snapshot, from
//  their ids in one store. Identities, versions and options compare by
//  their UTF-8 bytes, since Swift's `==` on strings is canonical
//  equivalence: two pattern lists spelled with different normal forms
//  match different text, so they are different options. When `swiftstats`
//  doesn't compare and a snapshot holds no syntax coupling, its reason
//  says that snapshot predates M7b (design §8.2): every pre-M7b snapshot is
//  another build, so this is where an old snapshot's missing coupling
//  shows.
//

import Foundation

/// Decides each collector's comparability.
enum Comparability {
    /// Collectors whose results SwiftStats' own code reads or maps, so they
    /// compare only when `swiftstats` does, with the reason they don't.
    private static let needingOwnBuild = [
        BuildAdapter.name: "SwiftStats' build differs, and its own code maps the timings and warnings",
        CoverageAdapter.name: "SwiftStats' build differs, and its own code maps the coverage",
        DependencyGraphAdapter.name: "SwiftStats' build differs, and its own code reads the graph",
        HistoryCollector.name: "SwiftStats' build differs, and its own code reads the history",
        EffectCollector.name: "SwiftStats' build differs, and its own code maps the side effects",
        IndexAdapter.name: "SwiftStats' build differs, and its own code reads the index",
        MutationAdapter.name: "SwiftStats' build differs, and its own code maps the mutants",
        PeripheryAdapter.name: "SwiftStats' build differs, and its own code maps the dead code"
    ]
    /// Collectors whose results come from the T1 build's output, so they
    /// compare only when `build` does too.
    private static let needingBuild: Set<String> = [IndexAdapter.name, PeripheryAdapter.name]
    /// Why a collector of `needingBuild` doesn't compare when `build`
    /// doesn't.
    private static let buildDiffers = "the build differs: the index and the dead code come from it"

    /// Each collector in either of two different snapshots, sorted by
    /// name.
    static func compare(_ old: SnapshotInfo, _ new: SnapshotInfo) -> [CollectorComparison] {
        compare(old, new, sameSnapshot: false)
    }

    /// Each collector in either snapshot, sorted by name. `sameSnapshot`
    /// says both sides are one stored snapshot, so a run with no build
    /// identity compares with itself; it is ignored when `old` and `new`
    /// differ, so it can't make two builds look the same.
    static func compare(
        _ old: SnapshotInfo,
        _ new: SnapshotInfo,
        sameSnapshot: Bool
    ) -> [CollectorComparison] {
        let oldRuns = Dictionary(old.collectors.map { ($0.name, $0) }) { first, _ in first }
        let newRuns = Dictionary(new.collectors.map { ($0.name, $0) }) { first, _ in first }
        let names = Set(oldRuns.keys).union(newRuns.keys).sorted()
        let oneRun = sameSnapshot && sameEncoding(old, new)
        let ownOutcome = outcome(oldRuns[SwiftStatsCollector.name], newRuns[SwiftStatsCollector.name], oneRun: oneRun)
        // One collector's outcome, given SwiftStats' own.
        func compared(_ name: String) -> (outcome: ComparisonOutcome, reason: String?) {
            let result = outcome(oldRuns[name], newRuns[name], oneRun: oneRun)
            if let reason = needingOwnBuild[name], result.outcome == .compared, ownOutcome.outcome != .compared {
                return (.notComparable, reason)
            }
            return result
        }
        let buildOutcome = compared(BuildAdapter.name)
        return names.map { name in
            var result = compared(name)
            if needingBuild.contains(name), result.outcome == .compared, buildOutcome.outcome != .compared {
                result = (.notComparable, buildDiffers)
            }
            return CollectorComparison(name: name, outcome: result.outcome, reason: result.reason)
        }
    }

    /// `collectors` with `swiftstats`' reason, when it doesn't compare,
    /// followed by "; the <older|newer> snapshot predates M7b" for each
    /// side without syntax coupling, older first (M7b, design §8.2).
    static func notingCoupling(
        _ collectors: [CollectorComparison],
        olderHasCoupling: Bool,
        newerHasCoupling: Bool
    ) -> [CollectorComparison] {
        let notes = predating(olderHasCoupling: olderHasCoupling, newerHasCoupling: newerHasCoupling)
        guard notes.isEmpty == false else {
            return collectors
        }
        return collectors.map { collector in
            guard collector.name == SwiftStatsCollector.name, collector.outcome != .compared else {
                return collector
            }
            return CollectorComparison(
                name: collector.name,
                outcome: collector.outcome,
                reason: ([collector.reason].compactMap(\.self) + notes).joined(separator: "; ")
            )
        }
    }

    /// "the <older|newer> snapshot predates M7b" for each side without
    /// syntax coupling, older first.
    static func predating(olderHasCoupling: Bool, newerHasCoupling: Bool) -> [String] {
        [("older", olderHasCoupling), ("newer", newerHasCoupling)].compactMap { side, hasCoupling in
            hasCoupling ? nil : "the \(side) snapshot predates M7b"
        }
    }

    /// Whether two runs of one collector compare, and why not; `oneRun`
    /// when they are one snapshot's run, which is its own build whether
    /// or not its identity is known.
    private static func outcome(
        _ old: CollectorRunInfo?,
        _ new: CollectorRunInfo?,
        oneRun: Bool
    ) -> (outcome: ComparisonOutcome, reason: String?) {
        guard let old, let new, old.state == .ran, new.state == .ran else {
            let reasons = [describe(old, side: "older"), describe(new, side: "newer")].compactMap(\.self)
            return (.notCollected, reasons.joined(separator: "; "))
        }
        guard oneRun == false else {
            return (.compared, nil)
        }
        guard let oldIdentity = old.identity, let newIdentity = new.identity else {
            return (.notComparable, "a build identity is unknown")
        }
        if sameBytes(oldIdentity, newIdentity) == false {
            return (.notComparable, "different builds")
        }
        if sameBytes(old.version, new.version) == false {
            return (.notComparable, "different versions")
        }
        if old.options.elementsEqual(new.options, by: sameBytes) == false {
            return (.notComparable, "different options")
        }
        return (.compared, nil)
    }

    /// Whether two snapshots' infos encode to the same bytes, since `==`
    /// on their strings is canonical equivalence; false when either
    /// can't be encoded.
    private static func sameEncoding(_ old: SnapshotInfo, _ new: SnapshotInfo) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let oldBytes = try? encoder.encode(old), let newBytes = try? encoder.encode(new) else {
            return false
        }
        return oldBytes == newBytes
    }

    /// Whether two texts are spelled with the same UTF-8 bytes; nil
    /// equals only nil.
    private static func sameBytes(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case let (left?, right?):
            left.utf8.elementsEqual(right.utf8)
        case (nil, nil):
            true
        default:
            false
        }
    }

    /// Why `run` gave nothing on `side`, or nil when it ran.
    private static func describe(_ run: CollectorRunInfo?, side: String) -> String? {
        guard let run else {
            return "not in the \(side) snapshot"
        }
        guard run.state != .ran else {
            return nil
        }
        return "\(run.state.rawValue) in the \(side) snapshot" + (run.reason.map { ": \($0)" } ?? "")
    }
}
