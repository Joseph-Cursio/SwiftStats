//
//  MutationMergePBT+ChainDefects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M1's chain checks (design D15, step 25c), each
//  written as a function of the merges' own reports: merging a run again
//  onto its own merge keeping a deleted entry, dropping a carried row,
//  carrying a retested path, leaving the copied runs naming the first base
//  or naming the first base itself, flipping whether it lists code no test
//  ran, or changing its mode; a later run's merge keeping a copied run's
//  base number, or its suspect test's; and a later run's merge keeping
//  the rows of a path its base held as rows only, though the run adds
//  that path back.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// `report` naming `base` as its base, listing code no test ran when
    /// `listsNotCovered`, in mode `mode`.
    static func replacing(
        _ report: MutationReport,
        base: MutationSource?,
        listsNotCovered: Bool,
        mode: MutationMode
    ) -> MutationReport {
        MutationReport(
            collectedAt: report.collectedAt,
            complete: report.complete,
            listsNotCovered: listsNotCovered,
            mode: mode,
            base: base,
            files: report.files,
            runs: report.runs,
            suspectTests: report.suspectTests,
            mutants: report.mutants,
            records: report.records,
            attachments: report.attachments,
            everyMutant: report.everyMutant,
            dropped: report.dropped,
            unmapped: report.unmapped
        )
    }

    @Test("""
        M1's idempotence check detects planted defects: a deleted entry kept, a carried row dropped, a retested \
        path carried, the copied runs still naming the first base, the merge naming the first base
        """)
    func idempotenceCheckDetects() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.threeRuns.links[0])
        let one = Self.merged(first, mapper: base.mapper).report
        let snapshot = MergeBase.base(one, at: MergeBase.commit(ofRun: 0))
        let again = MutationMerge(base: snapshot, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
            .report
        #expect(Self.checkIdempotent(one, again: again, source: snapshot.source))
        #expect(one.files.contains { $0.disposition == .deleted })
        PlantedDefect.expectDetected("a deleted entry kept", sourceLocation: #_sourceLocation) {
            Self.checkIdempotent(one, again: Self.replacing(again, files: one.files), source: snapshot.source)
        }
        let dropped = Array(again.mutants.dropFirst())
        PlantedDefect.expectDetected("a carried row dropped", sourceLocation: #_sourceLocation) {
            Self.checkIdempotent(one, again: Self.replacing(again, mutants: dropped), source: snapshot.source)
        }
        PlantedDefect.expectDetected("the copied runs still naming the first base", sourceLocation: #_sourceLocation) {
            Self.checkIdempotent(one, again: Self.replacing(again, runs: one.runs), source: snapshot.source)
        }
        PlantedDefect.expectDetected("the merge naming the first base", sourceLocation: #_sourceLocation) {
            let named = Self.replacing(again, base: one.base, listsNotCovered: again.listsNotCovered, mode: again.mode)
            return Self.checkIdempotent(one, again: named, source: snapshot.source)
        }
        let second = try base.applying(Self.threeRuns.links[1], run: 1, after: first, merged: one)
        let two = Self.merged(second, mapper: base.mapper).report
        let later = MergeBase.base(two, at: MergeBase.commit(ofRun: 1))
        let twice = MutationMerge(base: later, mapper: base.mapper, changes: second.changes)
            .merged(results: second.results, run: second.record, suspects: second.suspects)
            .report
        #expect(Self.checkIdempotent(two, again: twice, source: later.source))
        let carried = twice.files.map { file in
            file.disposition == .tested
                ? MutationFile(path: file.path, sha256: file.sha256, disposition: .carried, changedTest: false, run: 1)
                : file
        }
        #expect(carried != twice.files)
        PlantedDefect.expectDetected("a retested path carried", sourceLocation: #_sourceLocation) {
            Self.checkIdempotent(two, again: Self.replacing(twice, files: carried), source: later.source)
        }
    }

    @Test("""
        M1's idempotence check compares the whole report: it detects the merged again report's not-covered \
        listing flipped and its mode changed
        """)
    func idempotenceCheckDetectsReportFields() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.threeRuns.links[0])
        let one = Self.merged(first, mapper: base.mapper).report
        let snapshot = MergeBase.base(one, at: MergeBase.commit(ofRun: 0))
        let again = MutationMerge(base: snapshot, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
            .report
        #expect(Self.checkIdempotent(one, again: again, source: snapshot.source))
        PlantedDefect.expectDetected("the not-covered listing flipped", sourceLocation: #_sourceLocation) {
            let flipped = Self.replacing(
                again,
                base: again.base,
                listsNotCovered: again.listsNotCovered == false,
                mode: again.mode
            )
            return Self.checkIdempotent(one, again: flipped, source: snapshot.source)
        }
        PlantedDefect.expectDetected("the mode changed", sourceLocation: #_sourceLocation) {
            let full = Self.replacing(again, base: again.base, listsNotCovered: again.listsNotCovered, mode: .full)
            return Self.checkIdempotent(one, again: full, source: snapshot.source)
        }
    }

    @Test("""
        M1's referential integrity check detects planted defects on a later run: a copied run keeping its base \
        number, its rows and entries with it, and a base suspect test keeping its run's base number
        """)
    func referencesCheckDetectsInChains() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.renumbering.links[0])
        let once = Self.merged(first, mapper: base.mapper).report
        let second = try base.applying(Self.renumbering.links[1], run: 1, after: first, merged: once)
        let report = Self.merged(second, mapper: base.mapper).report
        #expect(report.runs.map(\.ordinal) == [0] && second.base.report.runs.count == 2)
        let kept = Self.replacing(
            report,
            files: report.files.map { file in
                MutationFile(
                    path: file.path,
                    sha256: file.sha256,
                    disposition: file.disposition,
                    changedTest: file.changedTest,
                    run: file.run.map { $0 + 1 }
                )
            },
            mutants: report.mutants.map { Self.edited($0, run: $0.run + 1, carried: $0.carried) },
            complete: report.complete,
            runs: report.runs.map { $0.renumbered($0.ordinal + 1, carriedFrom: $0.carriedFrom) }
        )
        PlantedDefect.expectDetected("a copied run keeping its base number", sourceLocation: #_sourceLocation) {
            Self.checkReferences(second, report: kept)
        }
        let suspects = report.suspectTests.map { test in
            MutationSuspectTest(
                name: test.name,
                file: test.file,
                run: test.run + 1,
                why: test.why,
                files: test.files,
                filesWithKills: test.filesWithKills
            )
        }
        PlantedDefect.expectDetected("a suspect test keeping its run's base number", sourceLocation: #_sourceLocation) {
            Self.checkReferences(second, report: Self.replacing(report, suspectTests: suspects))
        }
    }

    @Test("""
        M1's conservation check detects a planted defect on a later run: the rows of a path its base held as rows \
        only kept, though the run adds that path back
        """)
    func conservationCheckDetectsRowsAddedBackKept() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.rowsAddedBack.links[0])
        let one = Self.merged(first, mapper: base.mapper).report
        let second = try base.applying(Self.rowsAddedBack.links[1], run: 1, after: first, merged: one)
        let two = Self.merged(second, mapper: base.mapper).report
        let bounds = MergeModel.normal(MergeSlot.bounds.path)
        let rows = one.mutants.filter { MergeModel.normal($0.path) == bounds }
        #expect(Self.checkConservation(second, report: two) && rows.isEmpty == false)
        PlantedDefect.expectDetected("the rows of a path added back kept", sourceLocation: #_sourceLocation) {
            Self.checkConservation(second, report: Self.replacing(two, mutants: two.mutants + rows))
        }
    }
}
