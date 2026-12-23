//
//  StoreRoundTripPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  P12.4's planted defects: what a store that dropped a block's rows,
//  dated carried coverage by the snapshot, read a decomposed killer back
//  precomposed, read the coupling pairs, the commit log or the families'
//  changes back out of order, or read another scan's report back would
//  give, fed to the round trip's check; and what normalising that left a
//  block out, changed a block a second time, kept the order a list came
//  in or took each record's region coverage from its lines would give,
//  fed to the normal form's. Each check must detect each.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension StoreRoundTripPBT {
    /// `stored` with `coverage`, `mutation` and `couplingPairs` in place of
    /// its own.
    static func replacing(
        _ stored: StoredSnapshot,
        coverage: StoredCoverage?,
        mutation: StoredMutation?,
        couplingPairs: [CouplingPair]
    ) -> StoredSnapshot {
        StoredSnapshot(
            id: stored.id,
            info: stored.info,
            reportSchemaVersion: stored.reportSchemaVersion,
            functions: stored.functions,
            findings: stored.findings,
            rollups: stored.rollups,
            history: stored.history,
            familyHistory: stored.familyHistory,
            scanFacts: stored.scanFacts,
            candidates: stored.candidates,
            lawChecks: stored.lawChecks,
            cloneClasses: stored.cloneClasses,
            historyCommits: stored.historyCommits,
            familyChanges: stored.familyChanges,
            couplingPairs: couplingPairs,
            coverage: coverage,
            mutation: mutation,
            index: stored.index,
            build: stored.build,
            deadCode: stored.deadCode,
            executableTargets: stored.executableTargets,
            syntaxCoupling: stored.syntaxCoupling
        )
    }

    /// `stored` with `historyCommits` and `familyChanges` in place of its
    /// own.
    static func replacing(
        _ stored: StoredSnapshot,
        historyCommits: [HistoryLogEntry],
        familyChanges: [FamilyChangeRow]
    ) -> StoredSnapshot {
        StoredSnapshot(
            id: stored.id,
            info: stored.info,
            reportSchemaVersion: stored.reportSchemaVersion,
            functions: stored.functions,
            findings: stored.findings,
            rollups: stored.rollups,
            history: stored.history,
            familyHistory: stored.familyHistory,
            scanFacts: stored.scanFacts,
            candidates: stored.candidates,
            lawChecks: stored.lawChecks,
            cloneClasses: stored.cloneClasses,
            historyCommits: historyCommits,
            familyChanges: familyChanges,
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

    /// `report`'s mutants with every killer precomposed (NFC), their
    /// records and counts worked out again.
    static func precomposed(_ report: MutationReport) -> MutationReport {
        MutationSnapshots.changing(report, mode: report.mode, base: report.base) { mutant in
            StoreSampleBase.killed(mutant, by: mutant.killedBy.map(\.precomposedStringWithCanonicalMapping))
        }
    }

    /// `report` with its records reversed and its last unmapped entry left
    /// out, as `reversed` and `dropping` say.
    static func coverage(_ report: CoverageReport, reversed: Bool, dropping: Bool) -> CoverageReport {
        CoverageReport(
            records: reversed ? report.records.reversed() : report.records,
            attachments: report.attachments,
            unmapped: dropping ? report.unmapped.dropLast() : report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )
    }

    /// `report` with each record's region coverage taken from its lines,
    /// as a row that read the wrong column would put it back.
    static func regionsFromLines(_ report: CoverageReport) -> CoverageReport {
        CoverageReport(
            records: report.records.map { record in
                CoverageRecord(
                    key: record.key,
                    lines: record.lines,
                    regions: record.lines,
                    testTargets: record.testTargets,
                    reason: record.reason,
                    link: record.link,
                    linkedTests: record.linkedTests,
                    directTests: record.directTests
                )
            },
            attachments: report.attachments,
            unmapped: report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )
    }

    /// `blocks` with `coverage` and `mutation` in place of their own.
    static func replacing(_ blocks: StoreBlocks, coverage: CoverageReport?, mutation: MutationReport?) -> StoreBlocks {
        StoreBlocks(
            coverage: coverage,
            mutation: mutation,
            build: blocks.build,
            index: blocks.index,
            deadCode: blocks.deadCode
        )
    }

    /// The read backs of planted store defects, each named, made from
    /// `back`, what saving `saved` really gave; `other` is another scan's
    /// report.
    static func plantedReadBacks(
        of back: ReadBack,
        saved: ScannedSnapshot,
        other: ScanReport
    ) throws -> [(String, ReadBack)] {
        let stored = back.stored
        let mutation = try #require(stored.mutation?.report)
        let coverage = try #require(stored.coverage?.report)
        let pairs = stored.couplingPairs
        return [
            ("a block's rows dropped", ReadBack(
                report: back.report,
                stored: Self.replacing(stored, coverage: nil, mutation: stored.mutation, couplingPairs: pairs)
            )),
            ("carried coverage dated by the snapshot", ReadBack(
                report: back.report,
                stored: Self.replacing(
                    stored,
                    coverage: StoredCoverage(collectedAt: saved.info.date, report: coverage),
                    mutation: stored.mutation,
                    couplingPairs: pairs
                )
            )),
            ("a killer read back precomposed", ReadBack(
                report: back.report,
                stored: Self.replacing(
                    stored,
                    coverage: stored.coverage,
                    mutation: StoredMutation(report: Self.precomposed(mutation)),
                    couplingPairs: pairs
                )
            )),
            ("the coupling pairs read back reversed", ReadBack(
                report: back.report,
                stored: Self.replacing(
                    stored,
                    coverage: stored.coverage,
                    mutation: stored.mutation,
                    couplingPairs: pairs.reversed()
                )
            )),
            ("another scan's report read back", ReadBack(report: other, stored: stored))
        ] + Self.plantedHistoryReadBacks(of: back)
    }

    /// The read backs of planted store defects in the history's rows, each
    /// named, made from `back`, what saving really gave.
    static func plantedHistoryReadBacks(of back: ReadBack) -> [(String, ReadBack)] {
        let stored = back.stored
        return [
            ("the commit log read back reversed", ReadBack(
                report: back.report,
                stored: Self.replacing(
                    stored,
                    historyCommits: stored.historyCommits.reversed(),
                    familyChanges: stored.familyChanges
                )
            )),
            ("the families' changes read back reversed", ReadBack(
                report: back.report,
                stored: Self.replacing(
                    stored,
                    historyCommits: stored.historyCommits,
                    familyChanges: stored.familyChanges.reversed()
                )
            ))
        ]
    }

    @Test("planted defects' read backs fail the round trip's laws")
    func roundTripDefectsDetected() throws {
        let base = try StoreSampleBase.make()
        let input = Self.wholeCase(reversed: true)
        let saved = base.snapshot(for: input)
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let id = try made.store.save(
            saved,
            coverageCollectedAt: input.coverageCollectedAt,
            indexCollectedAt: input.indexCollectedAt
        )
        let back = ReadBack(report: try made.store.report(id: id), stored: try made.store.load(id: id))
        let expected = Self.normalised(StoreBlocks(saved.report))
        let mutation = try #require(back.stored.mutation?.report)
        let planted = try Self.plantedReadBacks(of: back, saved: saved, other: base.plain.report)

        #expect(Self.checkRoundTrip(input, saved: saved, expected: expected, read: .success(back)))
        #expect(Self.precomposed(mutation) == mutation)
        for (defect, read) in planted {
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkRoundTrip(input, saved: saved, expected: expected, read: .success(read))
            }
        }
    }

    @Test("planted defects' normal forms fail the normal form's laws")
    func normalFormDefectsDetected() throws {
        let base = try StoreSampleBase.make()
        let input = Self.wholeCase(reversed: true)
        let saved = StoreBlocks(base.snapshot(for: input).report)
        let once = Self.normalised(saved)
        let twice = Self.normalised(once)
        let coverage = try #require(once.coverage)
        let unmapped = Self.coverage(coverage, reversed: false, dropping: true)
        let unsorted = Self.coverage(coverage, reversed: true, dropping: false)
        let swapped = Self.replacing(once, coverage: Self.regionsFromLines(coverage), mutation: once.mutation)
        let planted: [(String, [StoreBlocks])] = [
            ("a block left out", [Self.replacing(once, coverage: once.coverage, mutation: nil), twice, once]),
            (
                "an unmapped entry dropped by normalising again",
                [once, Self.replacing(twice, coverage: unmapped, mutation: twice.mutation), once]
            ),
            (
                "the records' order kept",
                [once, twice, Self.replacing(once, coverage: unsorted, mutation: once.mutation)]
            ),
            ("each record's region coverage taken from its lines", [swapped, swapped, swapped])
        ]

        #expect(Self.checkNormalForm(input, saved: saved, once: once, twice: twice, scanOrder: once))
        for (defect, forms) in planted {
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkNormalForm(input, saved: saved, once: forms[0], twice: forms[1], scanOrder: forms[2])
            }
        }
    }
}
