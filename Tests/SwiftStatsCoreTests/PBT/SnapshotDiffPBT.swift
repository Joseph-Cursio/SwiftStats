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
/// named by its own side's file. Two bounds are modelled, not assumed
/// away: one the PRD draws, a key several families hold left unmatched
/// with a warning (§6.6, rule 1), so a self-diff shows it removed and
/// added; and one only the code draws, a collector that ran with no known
/// build identity not comparable (`Comparability`), even with itself, as
/// the Samples' T1 runs record none. PRD §6.6 says a self-diff is empty,
/// so the second is an assumed bound awaiting a decision (a section-0 row
/// candidate), pinned by a known issue in `unknownIdentitySelfDiff`. One
/// is assumed away: rule 4 matches a shared key's families by their body
/// hash when their bodies are longer than one stripped line, which rule
/// 1's "left unmatched" doesn't allow (an open product question), so the
/// shared-key Sample's bodies are one line each. It calls
/// `SnapshotDiff.diff` on snapshots read back from a store, so it doesn't
/// guard M2's `diff X X --rescan` bug, which was in the command layer
/// (design V20). The example suites (`SnapshotDiffTests`,
/// `CoverageDiffTests`, `MutationDiffTests`, `IndexDiffTests`) diff one
/// package each; each property here has examples calling its shared
/// check, and meta-tests that feed a planted defect's diff to it. It
/// scans a package per argument and saves to a store (cap 5 s).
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
            executableTargets: stored.executableTargets
        )
    }

    /// The keys several of `stored`'s families hold.
    static func sharedKeys(of stored: StoredSnapshot) -> Set<String> {
        let counts = Dictionary(grouping: FunctionFamily.families(stored.functions), by: \.id).mapValues(\.count)
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    /// The outcome collector `name` should have in `info` diffed with
    /// itself: not collected when it didn't run; not comparable when its
    /// build identity, `swiftstats`' (for a collector SwiftStats' code
    /// reads) or `build`'s (for the index and the dead code) is unknown;
    /// compared otherwise. Assumed bound: an unknown identity not
    /// comparable even with itself is `Comparability`'s rule, which PRD
    /// §6.6's empty self-diff contradicts; awaiting a decision, it is
    /// modelled as built and pinned by `unknownIdentitySelfDiff`.
    static func selfOutcome(of name: String, in info: SnapshotInfo) -> ComparisonOutcome {
        let runs = Dictionary(info.collectors.map { ($0.name, $0) }) { first, _ in first }
        let ran = { (collector: String) in runs[collector]?.state == .ran }
        let identified = { (collector: String) in ran(collector) && runs[collector]?.identity != nil }
        guard ran(name) else {
            return .notCollected
        }
        let own = identified(SwiftStatsCollector.name)
        let builds = identified(BuildAdapter.name) && own
        let compares = identified(name) && (needingOwnBuild.contains(name) == false || own)
            && (needingBuild.contains(name) == false || builds)
        return compares ? .compared : .notComparable
    }

    /// How `diff`, `stored` diffed with itself, and `reordered`, it diffed
    /// with itself in other row orders, break the self-diff's laws: one
    /// sentence each. No family but one of a key several families hold,
    /// when `swiftstats` compares; no function or roll-up delta; no test
    /// bundles changed; a warning for each such key and, when mutation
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
        let gaps = ownCompares && selfOutcome(of: MutationAdapter.name, in: info) == .compared
            && stored.mutation.flatMap { MutationGaps($0.report) } != nil
        let outcomes = diff.collectors.map { "\($0.name): \($0.outcome)" }
        let expected = Set(info.collectors.map(\.name)).sorted().map { "\($0): \(selfOutcome(of: $0, in: info))" }
        let named = shared.allSatisfy { key in diff.warnings.contains { $0.hasSuffix(key) } }
        return [
            (Set(diff.families.map(\.key)) == shared, "has families \(diff.families.map(\.key).prefix(3))"),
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
    /// several families hold, or an unknown build identity, says otherwise.
    /// Why it holds: PRD §6.6 ("a snapshot diffed with itself is empty
    /// even when a tool was missing"; rule 1, "a key held by several
    /// records ... is left unmatched, with a warning"; comparability, "the
    /// same build identity and options"); `SnapshotDiffReport.isEmpty`'s
    /// doc.
    /// Why it might not: fourteen Samples snapshots, no generator; two
    /// row orders (reversed, rotated); one Sample has a key two families
    /// hold (`sharedAccessorKey`) and one has mutation results with a gap
    /// (`fixtureUnresolved`); the shared key's bodies are one stripped
    /// line each, since the body hash matches longer ones (PRD §6.6 rule
    /// 4, though rule 1 says such a key is left unmatched: an open product
    /// question, so assumed away); a run with no build identity is
    /// modelled not comparable, as built, an assumed bound awaiting a
    /// decision (PRD §6.6 says the self-diff is empty; the known issue in
    /// `unknownIdentitySelfDiff`).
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

        let diff = SnapshotDiff.diff(stored, stored)
        let reordered = RowOrder.allCases.flatMap { order in
            [
                SnapshotDiff.diff(stored, Self.reordered(stored, order)),
                SnapshotDiff.diff(Self.reordered(stored, order), stored)
            ]
        }

        #expect(Self.checkSelfDiff(sample.testDescription, stored: stored, diff: diff, reordered: reordered))
    }
}
