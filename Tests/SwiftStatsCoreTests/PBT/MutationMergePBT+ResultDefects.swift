//
//  MutationMergePBT+ResultDefects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M1's checks on runs that wrote a results file
//  (design D15, step 25b), each written as a function of the merge's own
//  report: a retested path carried, a selected production path unlisted
//  though the run wrote results, a chosen test path retested, a path
//  chosen alone left unresolved; a retested path's base rows kept, a chosen
//  test path's rows dropped, a fresh row dropped, a fresh row marked
//  carried, a retested path in neither tree keeping its base rows; the
//  fresh rows naming the base's run, the run's own record naming the base,
//  its suspect tests numbered as the base's run, a retested entry naming
//  no run; the merge complete although the run's results aren't; and a
//  run that wrote a results file dated by the base, one that wrote none
//  dated otherwise.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The entry defects on runs with results the outcome check must
    /// detect.
    static let resultEntryDefects = [
        retesting("a retested path carried", MergeSlot.bounds.path, as: .carried, run: 0),
        retesting("a selected path unlisted with results", MergeSlot.signs.path, as: .unlisted, run: nil),
        retesting("a chosen test path retested", MergeSlot.signTests.caseRenamed, as: .tested, run: 1),
        retesting("a path chosen alone unresolved", MergeSlot.scale.path, as: .unresolved, run: nil)
    ]

    /// The defect `name`: `path`'s entry in `everyRetest` given
    /// `disposition` and `run`.
    static func retesting(
        _ name: String,
        _ path: String,
        as disposition: MutationFileDisposition,
        run: Int?
    ) -> EntryDefect {
        EntryDefect(name: name, input: everyRetest, path: path) { file in
            MutationFile(path: file.path, sha256: file.sha256, disposition: disposition, changedTest: false, run: run)
        }
    }

    /// `mutant` naming run `run`, marked `carried` or not.
    static func edited(_ mutant: Mutant, run: Int, carried: Bool) -> Mutant {
        Mutant(
            path: mutant.path,
            line: mutant.line,
            column: mutant.column,
            occurrence: mutant.occurrence,
            operatorID: mutant.operatorID,
            anchor: mutant.anchor,
            verdict: mutant.verdict,
            outcome: mutant.outcome,
            activated: mutant.activated,
            endedBy: mutant.endedBy,
            exitStatus: mutant.exitStatus,
            killedBy: mutant.killedBy,
            killedByComplete: mutant.killedByComplete,
            failedTestCount: mutant.failedTestCount,
            suspectOnly: mutant.suspectOnly,
            fileSHA256: mutant.fileSHA256,
            before: mutant.before,
            after: mutant.after,
            description: mutant.description,
            run: run,
            session: mutant.session,
            durationSeconds: mutant.durationSeconds,
            carried: carried,
            reused: mutant.reused,
            rerun: mutant.rerun,
            place: mutant.place,
            owner: mutant.owner,
            reason: mutant.reason
        )
    }

    /// `report` with its suspect tests replaced.
    static func replacing(_ report: MutationReport, suspectTests: [MutationSuspectTest]) -> MutationReport {
        MutationReport(
            collectedAt: report.collectedAt,
            complete: report.complete,
            listsNotCovered: report.listsNotCovered,
            mode: report.mode,
            base: report.base,
            files: report.files,
            runs: report.runs,
            suspectTests: suspectTests,
            mutants: report.mutants,
            records: report.records,
            attachments: report.attachments,
            everyMutant: report.everyMutant,
            dropped: report.dropped,
            unmapped: report.unmapped
        )
    }

    /// `report` dated `collectedAt`.
    static func dated(_ report: MutationReport, at collectedAt: String) -> MutationReport {
        MutationReport(
            collectedAt: collectedAt,
            complete: report.complete,
            listsNotCovered: report.listsNotCovered,
            mode: report.mode,
            base: report.base,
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

    @Test("M1's outcome check detects a planted defect on a run with results", arguments: resultEntryDefects)
    func outcomeCheckDetectsWithResults(_ defect: EntryDefect) throws {
        let base = try MergeBase.shared()
        let run = try base.applying(defect.input)
        let report = Self.merged(run, mapper: base.mapper).report
        let files = report.files.compactMap { file in
            Array(file.path.utf8) == Array(defect.path.utf8) ? defect.change(file) : file
        }
        #expect(files != report.files)

        PlantedDefect.expectDetected(defect.name, sourceLocation: #_sourceLocation) {
            Self.checkOutcome(run.states, report: Self.replacing(report, files: files))
        }
    }

    @Test("""
        M1's conservation check detects planted defects on a run with results: a retested path's base rows kept, a \
        chosen test path's rows dropped, a fresh row dropped, a fresh row marked carried
        """)
    func conservationCheckDetectsWithResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyRetest)
        let report = Self.merged(run, mapper: base.mapper).report
        let retested = run.base.report.mutants.filter { $0.path == MergeSlot.bounds.path }
        #expect(retested.isEmpty == false)
        PlantedDefect.expectDetected("a retested path's base rows kept", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(report, mutants: report.mutants + retested))
        }
        let chosen = report.mutants.filter { $0.path != MergeSlot.scaleTests.path }
        #expect(chosen.count < report.mutants.count)
        PlantedDefect.expectDetected("a chosen test path's rows dropped", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(report, mutants: chosen))
        }
        let fresh = report.mutants.filter { $0.carried == false }
        #expect(fresh.isEmpty == false)
        let dropped = report.mutants.filter { $0 != fresh.first }
        PlantedDefect.expectDetected("a fresh row dropped", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(report, mutants: dropped))
        }
        let marked = report.mutants.map { $0 == fresh.first ? Self.edited($0, run: $0.run, carried: true) : $0 }
        PlantedDefect.expectDetected("a fresh row marked carried", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(report, mutants: marked))
        }
    }

    @Test("""
        M1's conservation check detects a planted defect: a path in neither tree that the run has a mutant in keeping \
        its base rows beside the run's
        """)
    func conservationCheckDetectsRowsOnlyRetested() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.rowsOnlyRetested)
        let report = Self.merged(run, mapper: base.mapper).report
        let held = run.base.report.mutants.filter { $0.path == MergeSlot.unused.path }
        #expect(held.isEmpty == false)
        let kept = held.map { Self.edited($0, run: $0.run, carried: true) }
        let name = "a retested path in neither tree keeping its rows"
        PlantedDefect.expectDetected(name, sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(report, mutants: report.mutants + kept))
        }
    }

    @Test("""
        M1's referential integrity check detects planted defects on a run with results: fresh rows naming the base's \
        run, the run's own record naming the base, its suspect tests numbered as the base's run, a retested entry \
        naming no run
        """)
    func referencesCheckDetectsWithResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyRetest)
        let report = Self.merged(run, mapper: base.mapper).report
        #expect(report.runs.count == 2)
        let renamed = report.mutants.map { $0.carried ? $0 : Self.edited($0, run: 0, carried: $0.carried) }
        PlantedDefect.expectDetected("fresh rows naming the base's run", sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, mutants: renamed))
        }
        let named = report.runs.map { copy in
            copy.carriedFrom == nil ? copy.renumbered(copy.ordinal, carriedFrom: run.base.source) : copy
        }
        PlantedDefect.expectDetected("the run's own record naming the base", sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, runs: named))
        }
        let suspects = report.suspectTests.map { test in
            MutationSuspectTest(
                name: test.name,
                file: test.file,
                run: 0,
                why: test.why,
                files: test.files,
                filesWithKills: test.filesWithKills
            )
        }
        let renumbered = "the run's suspect tests numbered as the base's run"
        PlantedDefect.expectDetected(renumbered, sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, suspectTests: suspects))
        }
        let files = report.files.map { file in
            file.disposition == .tested
                ? MutationFile(path: file.path, sha256: file.sha256, disposition: .tested, changedTest: false, run: nil)
                : file
        }
        PlantedDefect.expectDetected("a retested entry naming no run", sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, files: files))
        }
    }

    @Test("M1's biconditional detects a planted defect: the merge complete although the run's results aren't")
    func completeCheckDetectsWithResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyProductionRetested)
        let report = Self.merged(run, mapper: base.mapper).report
        #expect(report.complete == false)
        let complete = Self.replacing(
            report,
            files: report.files,
            mutants: report.mutants,
            complete: true,
            runs: report.runs
        )
        let name = "the merge complete although the run's results aren't"
        PlantedDefect.expectDetected(name, sourceLocation: #_sourceLocation) {
            Self.checkComplete(run.states, results: run.runResults, report: complete)
        }
    }

    @Test("""
        M1's time check detects planted defects: a run that wrote a results file dated by the base, and one that \
        wrote none dated by another run
        """)
    func timeCheckDetects() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyRetest)
        let report = Self.merged(run, mapper: base.mapper).report
        let baseDate = run.base.report.collectedAt
        let started = try #require(run.record?.startedAt)
        #expect(started != baseDate && report.collectedAt == started)
        PlantedDefect.expectDetected("a run with results dated by the base", sourceLocation: #_sourceLocation) {
            Self.checkTime(run, report: Self.dated(report, at: baseDate))
        }
        let unrun = try base.applying(Self.everyOutcome)
        let merged = Self.merged(unrun, mapper: base.mapper).report
        #expect(merged.collectedAt == baseDate)
        PlantedDefect.expectDetected("a run without results dated by another run", sourceLocation: #_sourceLocation) {
            Self.checkTime(unrun, report: Self.dated(merged, at: started))
        }
    }
}
