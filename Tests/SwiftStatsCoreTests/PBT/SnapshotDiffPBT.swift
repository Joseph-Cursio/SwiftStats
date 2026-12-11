import Foundation
@testable import SwiftStatsCore
import Testing

/// Properties of `SnapshotDiff` over the Samples (design §4.5, P12.7; U4:
/// no snapshot generator, so `@Test(arguments:)` over `DiffSample` and
/// `DiffPair`): a snapshot diffed with itself has no families, no deltas,
/// no warnings and no roll-up delta, each collector compared or not
/// collected (PRD §6.6: "a snapshot diffed with itself is empty even when
/// a tool was missing"), and the order of the stored rows changes nothing
/// (the self-diff); and `diff(a, b)` adds what `diff(b, a)` removes, over
/// families whose key one family holds on each side, matching the same
/// families and mirroring every function and roll-up delta and the test
/// bundles (the symmetry, unblocked by U7), each added or removed family
/// named by its own side's file. One bound is modelled, not assumed
/// away: a key several families hold is left to the later rules with a
/// warning (PRD §6.6, rule 1, decided 2026-12-04), so the body hash
/// matches each of its families whose body is more than one stripped
/// line and whose hash no other such family holds (rule 4), and a
/// self-diff shows the rest removed and added. Each self-diff is one
/// stored snapshot's (`sameSnapshot`, as `SnapshotWorkspace.diff` sets it
/// from equal ids), so a collector that ran compares even with no known
/// build identity, as the Samples' T1 runs record none (§6.6);
/// `unknownIdentityDistinctSnapshots` shows two snapshots with none
/// still don't compare. It calls `SnapshotDiff.diff` on snapshots read
/// back from a store, so it doesn't guard M2's `diff X X --rescan` bug,
/// which was in the command layer (design V20). The example suites
/// (`SnapshotDiffTests`, `CoverageDiffTests`, `MutationDiffTests`,
/// `IndexDiffTests`) diff one package each; each property here has
/// examples calling its shared check, and meta-tests that feed a
/// planted defect's diff to it. It scans a package per argument and
/// saves to a store (cap 5 s).
@Suite("Snapshot diff: properties", .tags(.pbt))
struct SnapshotDiffPBT {
    /// An order the stored rows are put in, other than the store's.
    enum RowOrder: CaseIterable {
        /// Each list reversed.
        case reversed
        /// Each list's first half moved after its second.
        case rotated
    }

    /// The prefix of each test's temporary store directory.
    static let storePrefix = "SnapshotDiff"
    /// Collectors whose results SwiftStats' own code reads or maps, so
    /// they compare only when `swiftstats` does (`Comparability`).
    static let needingOwnBuild: Set = [
        BuildAdapter.name, CoverageAdapter.name, DependencyGraphAdapter.name, HistoryCollector.name,
        EffectCollector.name, IndexAdapter.name, MutationAdapter.name, PeripheryAdapter.name
    ]
    /// Collectors whose results come from the T1 build, so they compare
    /// only when `build` does too (`Comparability`).
    static let needingBuild: Set = [IndexAdapter.name, PeripheryAdapter.name]

    /// `list` in `order`.
    static func ordered<Element>(_ list: [Element], _ order: RowOrder) -> [Element] {
        switch order {
        case .reversed:
            list.reversed()

        case .rotated:
            Array(list.dropFirst(list.count / 2) + list.prefix(list.count / 2))
        }
    }

    /// `stored` with its function, finding and roll-up rows in `order`.
    static func reordered(_ stored: StoredSnapshot, _ order: RowOrder) -> StoredSnapshot {
        StoredSnapshot(
            id: stored.id,
            info: stored.info,
            reportSchemaVersion: stored.reportSchemaVersion,
            functions: ordered(stored.functions, order),
            findings: ordered(stored.findings, order),
            rollups: ordered(stored.rollups, order),
            history: stored.history,
            familyHistory: stored.familyHistory,
            scanFacts: stored.scanFacts,
            candidates: stored.candidates,
            lawChecks: stored.lawChecks,
            cloneClasses: stored.cloneClasses,
            historyCommits: stored.historyCommits,
            familyChanges: stored.familyChanges,
            couplingPairs: stored.couplingPairs,
            coverage: stored.coverage,
            mutation: stored.mutation,
            index: stored.index,
            build: stored.build,
            deadCode: stored.deadCode,
            executableTargets: stored.executableTargets,
            syntaxCoupling: stored.syntaxCoupling
        )
    }

    /// The keys several of `stored`'s families hold.
    static func sharedKeys(of stored: StoredSnapshot) -> Set<String> {
        let counts = Dictionary(grouping: FunctionFamily.families(stored.functions), by: \.id).mapValues(\.count)
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    /// The keys in `sharedKeys(of:)` with a family that `stored` diffed
    /// with itself leaves unmatched: rule 1 leaves such keys to the later
    /// rules (PRD §6.6), and the body hash matches a family only when its
    /// body is more than one stripped line and no other family left holds
    /// its body hash, kind and module (rule 4), so identical copies and
    /// one-line bodies stay unmatched. Rules 2 and 3 pair none of them in
    /// the Samples: no Sample's shared key has a file part naming one
    /// family's file, so its families share the key's form, and none has
    /// a root, so there is no USR to match by.
    static func unmatchedSharedKeys(of stored: StoredSnapshot) -> Set<String> {
        let shared = sharedKeys(of: stored)
        let left = FunctionFamily.families(stored.functions).filter { shared.contains($0.id) }
        let signature = { (family: FunctionFamily) in
            "\(family.bodyHash)\u{0}\(family.kind.rawValue)\u{0}\(family.module)"
        }
        let holders = Dictionary(grouping: left, by: signature).mapValues(\.count)
        return Set(left.filter { $0.bodyLines < 2 || holders[signature($0)] != 1 }.map(\.id))
    }

    /// The outcome collector `name` should have in `info`, one stored
    /// snapshot, diffed with itself: not collected when it didn't run; not
    /// comparable when `swiftstats` (for a collector SwiftStats' code
    /// reads) or `build` (for the index and the dead code) didn't run;
    /// compared otherwise, its build identity known or not, since a run is
    /// the same build as itself (PRD §6.6).
    static func selfOutcome(of name: String, in info: SnapshotInfo) -> ComparisonOutcome {
        let runs = Dictionary(info.collectors.map { ($0.name, $0) }) { first, _ in first }
        let ran = { (collector: String) in runs[collector]?.state == .ran }
        guard ran(name) else {
            return .notCollected
        }
        let own = ran(SwiftStatsCollector.name)
        let builds = ran(BuildAdapter.name) && own
        let compares = (needingOwnBuild.contains(name) == false || own)
            && (needingBuild.contains(name) == false || builds)
        return compares ? .compared : .notComparable
    }

    /// How `diff`, `stored` diffed with itself, and `reordered`, it diffed
    /// with itself in other row orders, break the self-diff's laws: one
    /// sentence each. No family but those of the keys
    /// `unmatchedSharedKeys(of:)` gives, when `swiftstats` compares; no
    /// function or roll-up delta; no test bundles changed; a warning for
    /// each key several families hold, matched or not, and, when mutation
    /// results compare and leave files out, one for that, and no other;
    /// each collector's outcome `selfOutcome(of:in:)`; and every reordered
    /// diff the same.
    static func selfDiffBreaches(
        stored: StoredSnapshot,
        diff: SnapshotDiffReport,
        reordered: [SnapshotDiffReport]
    ) -> [String] {
        let info = stored.info
        let ownCompares = selfOutcome(of: SwiftStatsCollector.name, in: info) == .compared
        let shared = ownCompares ? sharedKeys(of: stored) : []
        let unmatched = ownCompares ? unmatchedSharedKeys(of: stored) : []
        let gaps = ownCompares && selfOutcome(of: MutationAdapter.name, in: info) == .compared
            && stored.mutation.flatMap { MutationGaps($0.report) } != nil
        let outcomes = diff.collectors.map { "\($0.name): \($0.outcome)" }
        let expected = Set(info.collectors.map(\.name)).sorted().map { "\($0): \(selfOutcome(of: $0, in: info))" }
        let named = shared.allSatisfy { key in diff.warnings.contains { $0.hasSuffix(key) } }
        return [
            (Set(diff.families.map(\.key)) == unmatched, "has families \(diff.families.map(\.key).prefix(3))"),
            (diff.functions.isEmpty, "has \(diff.functions.count) function deltas"),
            (diff.rollups.isEmpty, "has \(diff.rollups.count) roll-up deltas"),
            (diff.bundles == nil, "has test bundles changed"),
            (diff.warnings.count == shared.count + (gaps ? 1 : 0) && named, "warns \(diff.warnings.prefix(2))"),
            (outcomes == expected, "has outcomes \(outcomes.filter { expected.contains($0) == false })"),
            (reordered.allSatisfy { $0 == diff }, "changes with the stored rows' order")
        ]
        .filter { $0.0 == false }
        .map(\.1)
    }

    /// Whether `diff` and `reordered` keep the self-diff's laws for
    /// `stored`, as `selfDiffBreaches` reads them, naming `subject`;
    /// records an issue for each breach.
    static func checkSelfDiff(
        _ subject: String,
        stored: StoredSnapshot,
        diff: SnapshotDiffReport,
        reordered: [SnapshotDiffReport]
    ) -> Bool {
        CarryLaws.report(selfDiffBreaches(stored: stored, diff: diff, reordered: reordered), subject: subject)
    }

    // MARK: P12.7, the self-diff

    /// Invariant: a snapshot diffed with itself has no families, no
    /// deltas, no warnings and no roll-up delta, each collector compared
    /// or not collected, whatever the stored rows' order, but where a key
    /// several families hold says otherwise: a warning for it, and its
    /// families the body hash can't match removed and added.
    /// Why it holds: PRD §6.6 ("a snapshot diffed with itself is empty
    /// even when a tool was missing"; rule 1, "a key held by several
    /// records ... is left to the later rules, with one warning for the
    /// key"; rule 4, a body hash held once on each side, the body more
    /// than one stripped line; comparability, within one stored snapshot
    /// a collector that ran is compared even when its build identity is
    /// unknown); `SnapshotDiffReport.isEmpty`'s doc.
    /// Why it might not: fourteen Samples snapshots, no generator; two
    /// row orders (reversed, rotated); one Sample has two keys two
    /// families hold each (`sharedAccessorKey`: one key's bodies one
    /// stripped line each, so unmatched, the other's two lines each and
    /// distinct, so matched by the body hash) and one has mutation results
    /// with a gap (`fixtureUnresolved`); identical copies of a body of
    /// several lines are in no Sample, so examples show them
    /// (`sharedKeyCopiesSelfDiff`, `FamilyMatchingTests.duplicateKeys`);
    /// the model of the later rules is rule 4's alone; each diff passes
    /// `sameSnapshot` itself, so `SnapshotWorkspace.diff` setting it from
    /// equal ids is left to `WorkspaceTests.unknownIdentitySelfDiff`.
    /// Oracle: postconditions, and a model of comparability on one
    /// snapshot; planted defects (in a scratch copy) listed in the step
    /// notes, each detected 1 of 1 over the arguments.
    /// Tier: Strict (stop-ship).
    @Test(
        "a snapshot diffed with itself has no families, deltas or warnings, whatever its stored rows' order",
        .timeLimit(PBTBudget.timeLimit),
        arguments: DiffSample.allCases
    )
    func selfDiffIsEmpty(sample: DiffSample) throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let stored = try made.store.load(id: try made.store.save(try sample.snapshot()))

        let diff = SnapshotDiff.diff(stored, stored, sameSnapshot: true)
        let reordered = RowOrder.allCases.flatMap { order in
            [
                SnapshotDiff.diff(stored, Self.reordered(stored, order), sameSnapshot: true),
                SnapshotDiff.diff(Self.reordered(stored, order), stored, sameSnapshot: true)
            ]
        }

        #expect(Self.checkSelfDiff(sample.testDescription, stored: stored, diff: diff, reordered: reordered))
    }
}
