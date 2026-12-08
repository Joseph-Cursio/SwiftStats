//
//  SnapshotDiffPBT+Symmetry.swift
//  SwiftStatsCoreTests
//
//  P12.7's symmetry clause, which waited on U7 (B19): with the body-hash
//  match needing more than one stripped line on both sides (decided
//  2026-12-01, PRD §6.6 rule 4), every matching rule asks the same of
//  each side, so `diff(a, b)` adds what `diff(b, a)` removes, matches the
//  same families with the same statuses, method and files, mirrors each
//  function and roll-up delta and the test bundles, and gives each
//  collector the same outcome; and each way, a family added or removed
//  names its file on its own side only; and both ways warn of the same
//  keys several families hold (decided 2026-12-04, PRD §6.6 rule 1: once,
//  whichever side holds the key). Over resolved unique keys: a family
//  whose key several families of its side hold is left out of the
//  pairings. Its check, property and the reorderings it shares with the
//  self-diff.
//

@testable import SwiftStatsCore
import Testing

extension SnapshotDiffPBT {
    /// What a family change says about a pairing, so a change of
    /// `diff(b, a)` reads as the matching change of `diff(a, b)` with its
    /// keys and files swapped.
    struct Pairing: Hashable {
        /// The key on the older side, or nil when added.
        let older: String?
        /// The key on the newer side, or nil when removed.
        let newer: String?
        /// The file on the older side, as the change gives it.
        let olderFile: String?
        /// The file on the newer side, as the change gives it.
        let newerFile: String?
        /// The statuses.
        let statuses: [FamilyStatus]
        /// How the families were matched.
        let method: MatchMethod?
    }

    /// The two snapshots a pair diffs.
    struct Sides {
        /// The snapshot diffed as the older first.
        let older: StoredSnapshot
        /// The snapshot diffed as the newer first.
        let newer: StoredSnapshot
    }

    /// The pairings `diff` reports, over keys outside `shared`, swapped
    /// when `swapped` says so.
    static func pairings(of diff: SnapshotDiffReport, outside shared: Set<String>, swapped: Bool) -> Set<Pairing> {
        Set(diff.families.compactMap { change in
            let isAdded = change.statuses == [.added]
            let older = isAdded ? nil : change.oldKey
            let newer = change.statuses == [.removed] ? nil : change.key
            guard [older, newer].compactMap(\.self).allSatisfy({ shared.contains($0) == false }) else {
                return nil
            }
            let files = (change.oldFile, change.newFile)
            return swapped
                ? Pairing(
                    older: newer,
                    newer: older,
                    olderFile: files.1,
                    newerFile: files.0,
                    statuses: Self.swapped(change.statuses),
                    method: change.matchedBy
                )
                : Pairing(
                    older: older,
                    newer: newer,
                    olderFile: files.0,
                    newerFile: files.1,
                    statuses: change.statuses,
                    method: change.matchedBy
                )
        })
    }

    /// The changes of `diff` for a family added or removed that don't
    /// name it as `FamilyChange` says: a removed family has its older key
    /// and file and no newer file; an added one its newer file and no
    /// older key or file.
    static func misnamedUnmatched(in diff: SnapshotDiffReport) -> [FamilyChange] {
        diff.families.filter { change in
            switch change.statuses {
            case [.removed]:
                change.oldKey == nil || change.oldFile == nil || change.newFile != nil

            case [.added]:
                change.oldKey != nil || change.oldFile != nil || change.newFile == nil

            default:
                false
            }
        }
    }

    /// `statuses` as the other direction reads them: added and removed
    /// swapped.
    static func swapped(_ statuses: [FamilyStatus]) -> [FamilyStatus] {
        statuses.map { status in
            switch status {
            case .added:
                .removed

            case .removed:
                .added

            default:
                status
            }
        }
    }

    /// `diff`'s roll-up deltas as text, before and after swapped when
    /// `swapped` says so.
    static func rollupLines(of diff: SnapshotDiffReport, swapped: Bool) -> [String] {
        diff.rollups.map { row in
            let (before, after) = swapped ? (row.delta.after, row.delta.before) : (row.delta.before, row.delta.after)
            let place = "\(row.scope.rawValue) \(row.name) \(row.collector) \(row.delta.metric)"
            return place + ": \(String(describing: before)) -> \(String(describing: after))"
        }
    }

    /// `diff`'s function deltas as text, sorted, each metric's before and
    /// after swapped when `swapped` says so, each under its key when
    /// `kept` holds it (a key on both sides, so a delta's key either way),
    /// else under "a renamed record" (the newer side's key differs each
    /// way).
    static func functionLines(of diff: SnapshotDiffReport, kept: Set<String>, swapped: Bool) -> [String] {
        diff.functions.map { delta in
            let metrics = delta.metrics.map { metric in
                let (before, after) = swapped ? (metric.after, metric.before) : (metric.before, metric.after)
                return "\(metric.metric): \(String(describing: before)) -> \(String(describing: after))"
            }
            return (kept.contains(delta.key) ? delta.key : "a renamed record") + " " + metrics.joined(separator: ", ")
        }
        .sorted()
    }

    /// How `forward` (`sides`' older diffed with its newer), `backward`
    /// (the newer with the older) and `reordered` (`forward` again over the rows in
    /// other orders) break the symmetry: one sentence each. Over keys one
    /// family holds on each side, `forward` adds what `backward` removes,
    /// removes what it adds and matches the same families with the same
    /// statuses, method and files; each way, every family added or removed
    /// names its key and file on its own side only; each function delta
    /// and roll-up delta is the other's mirrored; the test bundles added
    /// are the others removed; each collector has the same outcome; the
    /// keys several families hold are warned of alike; and every
    /// reordered diff is `forward`.
    static func symmetryBreaches(
        _ sides: Sides,
        forward: SnapshotDiffReport,
        backward: SnapshotDiffReport,
        reordered: [SnapshotDiffReport]
    ) -> [String] {
        let shared = sharedKeys(of: sides.older).union(sharedKeys(of: sides.newer))
        let ahead = pairings(of: forward, outside: shared, swapped: false)
        let behind = pairings(of: backward, outside: shared, swapped: true)
        let kept = Set(sides.older.functions.map(\.key)).intersection(sides.newer.functions.map(\.key))
        let functionsMirrored = functionLines(of: forward, kept: kept, swapped: false)
            == functionLines(of: backward, kept: kept, swapped: true)
        let rollupsMirrored = rollupLines(of: forward, swapped: false) == rollupLines(of: backward, swapped: true)
        let outcomes = { (diff: SnapshotDiffReport) in diff.collectors.map { "\($0.name): \($0.outcome)" } }
        let misnamed = misnamedUnmatched(in: forward) + misnamedUnmatched(in: backward)
        let keyWarnings = { (diff: SnapshotDiffReport) in
            diff.warnings.filter { $0.hasPrefix(FamilyMatcher.sharedKeyWarning("")) }
        }
        return [
            (ahead == behind, "pairs \(ahead.subtracting(behind).count) families one way only"),
            (misnamed.isEmpty, "names \(misnamed.count) added or removed families on the wrong side"),
            (functionsMirrored, "doesn't mirror a function's delta"),
            (rollupsMirrored, "doesn't mirror a roll-up delta"),
            (forward.bundles?.added == backward.bundles?.removed, "adds test bundles the other way doesn't remove"),
            (forward.bundles?.removed == backward.bundles?.added, "removes test bundles the other way doesn't add"),
            (outcomes(forward) == outcomes(backward), "compares collectors differently each way"),
            (keyWarnings(forward) == keyWarnings(backward), "warns of shared keys differently each way"),
            (reordered.allSatisfy { $0 == forward }, "changes with the stored rows' order")
        ]
        .filter { $0.0 == false }
        .map(\.1)
    }

    /// Whether the diffs keep the symmetry, as `symmetryBreaches` reads
    /// them, naming `subject`; records an issue for each breach.
    static func checkSymmetry(
        _ subject: String,
        sides: Sides,
        forward: SnapshotDiffReport,
        backward: SnapshotDiffReport,
        reordered: [SnapshotDiffReport]
    ) -> Bool {
        CarryLaws.report(
            symmetryBreaches(sides, forward: forward, backward: backward, reordered: reordered),
            subject: subject
        )
    }

    // MARK: P12.7, the symmetry

    /// Invariant: `diff(a, b)` adds what `diff(b, a)` removes and matches
    /// the same families alike, files included, over keys one family holds
    /// on each side, mirroring every function and roll-up delta and the
    /// test bundles, whatever the stored rows' order; a family added or
    /// removed names its file on its own side only; and both ways warn of
    /// the same keys several families hold.
    /// Why it holds: PRD §6.6's matching rules each ask the same of both
    /// sides ("held by exactly one ... on each side"; rule 4, "more than
    /// one stripped line on both sides", decided with U7 on 2026-12-01;
    /// rule 1 warns once of a key several records hold on either side,
    /// decided 2026-12-04);
    /// the statuses compare the two sides alike; a delta is before and
    /// after; `FamilyChange`'s doc ("its file in the older snapshot; nil
    /// when added").
    /// Why it might not: nine pairs of Samples, no generator; one pair
    /// changes two matched functions' metrics (`kit()` and `total()`
    /// grown) and the test bundles, so those clauses rest on it; the
    /// report's order is not compared, so an example pins the function
    /// deltas' (`grownMirrors`); a function delta of a renamed
    /// record is mirrored by its metrics, not its key; a key several
    /// families hold is left out of the pairings (rule 1 leaves it to the
    /// later rules on both sides alike, decided 2026-12-04, and the body
    /// hash asks the same of each side); of the warnings, only rule 1's key
    /// warnings are compared, since the mutation-gap warning names a side;
    /// no pair here has a key shared on one side only, so an example
    /// shows one (`newerOnlySharedKeyMirrors`).
    /// Oracle: metamorphic (the diff the other way); planted defects (in a
    /// scratch copy) listed in the step notes, each detected 1 of 1 over
    /// the arguments.
    /// Tier: Strict (stop-ship).
    @Test(
        "a diff adds what the diff the other way removes, matching the same families and mirroring each delta",
        .timeLimit(PBTBudget.timeLimit),
        arguments: DiffPair.all
    )
    func diffMirrorsTheOtherWay(pair: DiffPair) throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try pair.older.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try pair.newer.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)
        let reordered = RowOrder.allCases.map { order in
            SnapshotDiff.diff(Self.reordered(older, order), Self.reordered(newer, order))
        }

        #expect(Self.checkSymmetry(
            pair.testDescription,
            sides: Sides(older: older, newer: newer),
            forward: forward,
            backward: backward,
            reordered: reordered
        ))
    }
}
