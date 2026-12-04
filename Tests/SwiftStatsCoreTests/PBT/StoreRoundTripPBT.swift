import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the snapshot store's round trip (design §4.5, P12.4; U4:
/// the slim store tier, decisions over the existing Samples, no snapshot
/// generator): a scan saved to a fresh store reads its report back whole
/// (PRD §9 keeps "the whole scan report"), and each collector's block
/// back from its rows as the rows normalise it, dated as saved, beside
/// the M4 facts as the report holds them and the history's rows (its run,
/// commit log, families' histories and changes, and coupling pairs) as
/// the store reads them back (the round trip); and normalising a block
/// keeps its contents, only reordering its lists, normalising twice
/// changes nothing, nor does the order of the lists the rows put back in
/// the scan JSON's order (the normal form). Each block's rows say "the
/// rows hold the report whole, and it is put back together in the scan
/// JSON's order, so a scan builds its ... results through them
/// (`normalized(_:)`)" (`CoverageRows`, `MutationRows`, `BuildRows`,
/// `IndexRows`, `DeadCodeRows`): the store's reading must agree with the
/// in-memory one, which must hold what was saved, and a scan's JSON must
/// be a fixed point. The example suites (`StoreCoverageTests`,
/// `StoreMutationTests`, `StoreIndexTests`, `StoreRowTests`) check one
/// Sample each, whole; here every subset of blocks and records is saved,
/// in either order, with Unicode killers. Each property has examples
/// calling its shared check, and meta-tests feed planted defects' read
/// backs to it. The round trip saves to a store (cap 5 s); the normal
/// form saves nothing but scans the library once, as the round trip does,
/// so it parses files (cap 5 s).
@Suite("Store round trip: properties", .tags(.pbt))
struct StoreRoundTripPBT {
    /// What saving and reading back gives: the report, and the snapshot
    /// with its rows.
    struct ReadBack {
        /// The stored report, read back.
        let report: ScanReport
        /// The snapshot with its rows, read back.
        let stored: StoredSnapshot
    }

    /// The round trip's base runs: the design's 25 (§4.5). A run opens a
    /// fresh store, saves a snapshot and reads it back twice, about 15
    /// milliseconds in a debug build, most of it the store's migrations.
    /// Each class the round trip requires comes in about half of
    /// `StoreGenTests`' 1,000 draws or more, the rarest 468 (records in
    /// scan order); design D14: `(1 - 0.468)^25`, about 1.4 * 10^-7, is
    /// the chance a run misses it.
    static let roundTripRuns = 25
    /// The prefix of each run's temporary store directory.
    static let storePrefix = "StoreRoundTrip"
    /// What the tally counts for a case keeping some records, not all.
    static let recordLeftOut = "a record left out"
    /// What it counts for records saved in reverse scan order.
    static let recordsReversed = "records in reverse scan order"
    /// What it counts for records saved in scan order.
    static let recordsInOrder = "records in scan order"
    /// What it counts for the sorted lists saved reversed.
    static let listsReversed = "lists reversed"
    /// What it counts for the sorted lists saved in scan order.
    static let listsInOrder = "lists in scan order"
    /// What it counts for kept mutants killed by Unicode names.
    static let killersSaved = "Unicode killers saved"
    /// What it counts for coverage and T1 results dated apart.
    static let datedApart = "dated apart"
    /// What it counts for blocks dated by the snapshot.
    static let datedBySnapshot = "dated by the snapshot"

    /// The classes the round trip must reach: each block saved and left
    /// out, and every other decision either way, but for keeping every
    /// record, in its `roundTripRuns` runs.
    static let roundTripAntecedents = StoreBlock.allCases.flatMap { [saved($0), leftOut($0)] }
        + [recordLeftOut, recordsReversed, recordsInOrder, listsReversed, listsInOrder, killersSaved]
        + [datedApart, datedBySnapshot]

    /// What the tally counts for `block` saved.
    static func saved(_ block: StoreBlock) -> String {
        "\(block.rawValue) saved"
    }

    /// What the tally counts for `block` left out.
    static func leftOut(_ block: StoreBlock) -> String {
        "\(block.rawValue) left out"
    }

    /// The classes `input` falls in over `base`.
    static func labels(of input: StoreCase, in base: StoreSampleBase) -> [String] {
        let keptAll = (0..<base.recordCount).allSatisfy(input.keeps(record:))
        let killers = input.saves(.mutation) && base.mutation.mutants.indices.contains { position in
            input.keeps(mutant: position) && base.mutation.mutants[position].killedBy.isEmpty == false
        }
        let blocks = StoreBlock.allCases.map { input.saves($0) ? saved($0) : leftOut($0) }
        let decisions = [
            (keptAll == false, recordLeftOut),
            (input.recordsReversed, recordsReversed),
            (input.recordsReversed == false, recordsInOrder),
            (input.listsReversed, listsReversed),
            (input.listsReversed == false, listsInOrder),
            (killers, killersSaved),
            (input.datedApart, datedApart),
            (input.datedApart == false, datedBySnapshot)
        ]
        return blocks + decisions.filter(\.0).map(\.1)
    }

    /// The date each block of `saved` should read back as collected at:
    /// coverage's and the T1 results' as `input` dates them, else the
    /// snapshot's; nil for a block not saved. Mutation results keep the
    /// date they record, which is no column of the read back.
    static func dates(_ input: StoreCase, saved: ScannedSnapshot) -> [String?] {
        let report = saved.report
        let date = saved.info.date
        let indexDate = input.indexCollectedAt ?? date
        return [
            report.coverage.map { _ in input.coverageCollectedAt ?? date },
            report.build.map { _ in indexDate },
            report.index.map { _ in indexDate },
            report.deadCode.map { _ in indexDate }
        ]
    }

    /// The dates `stored`'s blocks read back as collected at, in the order
    /// of `dates(_:saved:)`.
    static func dates(of stored: StoredSnapshot) -> [String?] {
        [
            stored.coverage?.collectedAt,
            stored.build?.collectedAt,
            stored.index?.collectedAt,
            stored.deadCode?.collectedAt
        ]
    }

    /// `value`'s JSON fields but `left`, keys sorted, so a row and the
    /// history it is made from compare field by field, not through the
    /// row's own initialiser.
    static func fields(_ value: some Encodable, leaving left: String) -> Data {
        let data = (try? JSONEncoder().encode(value)) ?? Data()
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let kept = object.filter { $0.key != left }
        return (try? JSONSerialization.data(withJSONObject: kept, options: [.sortedKeys])) ?? Data()
    }

    /// How `stored` breaks the history's rows for `report`'s history: its
    /// run, its commit log in log order (`StoredSnapshot.historyCommits`),
    /// its families' histories by file, line and family, and their
    /// changes by family, file and position (`familyChanges`), as the
    /// store reads them back (`SnapshotStore+Rows`), and its coupling
    /// pairs in the history block's order; none when it holds none.
    static func historyBreaches(_ report: ScanReport, stored: StoredSnapshot) -> [String] {
        let history = report.history
        let families = (history?.families ?? [])
            .sorted { ($0.file, $0.line, $0.family) < ($1.file, $1.line, $1.family) }
        let changes = families.flatMap { family in
            (family.changedBy?.ordinals ?? []).map { (family.family, family.file, $0) }
        }
        .sorted { $0 < $1 }
        let run = { (row: HistoryRunRow) in
            [row.commitHash, row.date, "\(row.windowDays)", row.windowStart, row.mergeStyle.rawValue]
                + ["\(row.commits)", "\(row.windowCommits)"]
        }
        let ran = history.map { item in
            [item.commit, item.date, "\(item.windowDays)", item.windowStart, item.mergeStyle.rawValue]
                + ["\(item.commits)", "\(item.windowCommits)"]
        }
        let familyRows = stored.familyHistory.map { fields($0, leaving: "snapshotId") }
        let familiesKept = familyRows == families.map { fields($0, leaving: "changedBy") }
        let changeRows = stored.familyChanges.map { "\($0.family) \($0.file) \($0.commitOrdinal)" }
        return [
            (stored.history.map(run) == ran, "reads the history run back changed"),
            (stored.historyCommits == history?.commitLog ?? [], "reads the commit log back changed"),
            (familiesKept, "reads the families' history back changed"),
            (changeRows == changes.map { "\($0.0) \($0.1) \($0.2)" }, "reads the families' changes back changed"),
            (stored.couplingPairs == history?.coupling ?? [], "reads the coupling pairs back changed")
        ]
        .filter { $0.0 == false }
        .map(\.1)
    }

    /// How `read`, what saving `saved` (`input` over the Samples) and
    /// reading it back gave, breaks the round trip, given `expected`, the
    /// blocks as their rows normalise them: one sentence each. Saving and
    /// reading back must not throw; the report must read back equal and
    /// with the same JSON bytes; each block must read back as `expected`
    /// holds it, by value and bytes, dated as `input` says; the M4 facts
    /// as the report holds them; and the history as `historyBreaches`
    /// reads it.
    static func roundTripBreaches(
        _ input: StoreCase,
        saved: ScannedSnapshot,
        expected: StoreBlocks,
        read: Result<ReadBack, any Error>
    ) -> [String] {
        let back: ReadBack
        switch read {
        case .success(let value):
            back = value

        case .failure(let error):
            return ["throws saving or reading back: \(error)"]
        }
        let report = saved.report
        let stored = back.stored
        let factsKept = stored.candidates == report.properties?.candidates ?? []
            && stored.lawChecks == report.laws.checks
            && stored.cloneClasses == report.clones?.classes ?? []
        return [
            (back.report == report, "reads its report back changed"),
            (StoreBlocks.json(back.report) == StoreBlocks.json(report), "reads its report back with other bytes"),
            (StoreBlocks(stored) == expected, "reads a block back other than its rows normalise it"),
            (StoreBlocks(stored).json == expected.json, "reads a block back with other bytes than normalised"),
            (dates(of: stored) == dates(input, saved: saved), "reads a block back dated \(dates(of: stored))"),
            (factsKept, "reads the M4 facts back changed")
        ]
        .filter { $0.0 == false }
        .map(\.1) + historyBreaches(report, stored: stored)
    }

    /// Whether `read` keeps the round trip's laws for `input`, as
    /// `roundTripBreaches` reads them; records an issue for each breach.
    static func checkRoundTrip(
        _ input: StoreCase,
        saved: ScannedSnapshot,
        expected: StoreBlocks,
        read: Result<ReadBack, any Error>
    ) -> Bool {
        CarryLaws.report(
            roundTripBreaches(input, saved: saved, expected: expected, read: read),
            subject: input.testDescription
        )
    }

    // MARK: P12.4, the round trip

    /// Invariant: a scan saved to a fresh store reads its report back
    /// whole, each collector's block back from its rows as they normalise
    /// it and dated as saved, its M4 facts as the report holds them, and
    /// its history's rows as the store reads them back.
    /// Why it holds: PRD §9 (the store keeps "the whole scan report");
    /// `SnapshotStore.save`'s doc (coverage "dated `coverageCollectedAt`
    /// when given ..., else the snapshot's own date", T1 results likewise);
    /// each rows type's `normalized(_:)` doc ("`report` as its rows read it
    /// back"); `SnapshotStore+Rows`' `snapshot(id:in:)` and
    /// `StoredSnapshot`'s docs (the commit log "newest first", the
    /// families' changes "by family, file, then position").
    /// Why it might not: one small library and the Samples' blocks, every
    /// subset; a block's records follow the scan's as a scan's do (the
    /// index lists each kept record, the build times only kept ones, the
    /// history follows only kept records' families); rows are read by
    /// `load(id:)`, not the carries' readers; mutation results keep their
    /// own date, which nothing here varies; the history has no notes of
    /// fix, revert or sweep commits, which the store keeps no rows for.
    /// Oracle: the report as saved, each block's `normalized(_:)` and
    /// JSON bytes, the history's rows in the order the store reads them
    /// (it has no `normalized(_:)`); planted defects (in a scratch copy) listed in the step
    /// notes, each detected in 20 of 20 runs.
    /// Tier: Strict (stop-ship).
    @Test(
        "a saved scan reads back its report whole, and each block as its rows normalise it, dated as saved",
        .timeLimit(PBTBudget.timeLimit)
    )
    func savedScanReadsBack() async throws {
        let base = try StoreSampleBase.make()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.roundTripRuns), input: StoreGen.cases) { input in
            PBTTrace.note(input)
            Self.labels(of: input, in: base).forEach(tally.fire)
            let saved = base.snapshot(for: input)
            let read = Result { () throws -> ReadBack in
                let made = try TemporaryStore(Self.storePrefix)
                defer { made.remove() }
                let id = try made.store.save(
                    saved,
                    coverageCollectedAt: input.coverageCollectedAt,
                    indexCollectedAt: input.indexCollectedAt
                )
                return ReadBack(report: try made.store.report(id: id), stored: try made.store.load(id: id))
            }
            let expected = StoreBlocks(
                coverage: saved.report.coverage.map { CoverageRows.normalized($0) },
                mutation: saved.report.mutation.map { MutationRows.normalized($0) },
                build: saved.report.build.map { BuildRows.normalized($0) },
                index: saved.report.index.map { IndexRows.normalized($0) },
                deadCode: saved.report.deadCode.map { DeadCodeRows.normalized($0) }
            )
            if Self.checkRoundTrip(input, saved: saved, expected: expected, read: read) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.roundTripAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
