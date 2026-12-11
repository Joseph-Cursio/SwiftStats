//
//  StoreSampleBase+Blocks.swift
//  SwiftStatsCoreTests
//
//  Each block a store round-trip case saves, made from the Samples' block
//  as its decisions say. The index lists exactly the kept records in
//  their saved order, and the build times only kept records: a scan's
//  index lists every record (`IndexCarrySamples.held`), and its build maps
//  timings only to records (`TimingMapper`), so the store writes both as
//  `function` columns (`FunctionRow+Index`). Mutants are left out every
//  few, their records and counts worked out again, and the kept mutants a
//  test killed get Unicode killers. Reversed lists are the ones each
//  block's rows put back in the scan JSON's order (the rows' `report()`
//  docs): coverage records, attachments and files; build records and
//  attachments; index units, module edges, types, family references,
//  family-type references and files; dead-code entries and covered
//  records; mutation files, mutants, records and attachments; history's
//  family histories, which the store reads back by file, line and family
//  (`SnapshotStore+Rows`), their records kept as the scan's. Coverage's
//  unmapped entries, the index's listings and the mutation runs keep the
//  order they are stored in, so they aren't reversed.
//

@testable import SwiftStatsCore

extension StoreSampleBase {
    /// `list` reversed when `reversed` says so.
    private static func ordered<Element>(_ list: [Element], reversed: Bool) -> [Element] {
        reversed ? list.reversed() : list
    }

    /// `mutant` killed by `names`.
    static func killed(_ mutant: Mutant, by names: [String]) -> Mutant {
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
            killedBy: names,
            killedByComplete: mutant.killedByComplete,
            failedTestCount: mutant.failedTestCount,
            suspectOnly: mutant.suspectOnly,
            fileSHA256: mutant.fileSHA256,
            before: mutant.before,
            after: mutant.after,
            description: mutant.description,
            run: mutant.run,
            session: mutant.session,
            durationSeconds: mutant.durationSeconds,
            carried: mutant.carried,
            reused: mutant.reused,
            rerun: mutant.rerun,
            place: mutant.place,
            owner: mutant.owner,
            reason: mutant.reason
        )
    }

    /// The killers of the mutant at `position`, from `offset` on.
    static func killers(at position: Int, from offset: Int) -> [String] {
        (0..<killersPerMutant).map { killers[(offset + position + $0) % killers.count] }
    }

    /// The coverage `input` saves.
    func coverage(for input: StoreCase) -> CoverageReport {
        let reversed = input.listsReversed
        return CoverageReport(
            records: Self.ordered(coverage.records, reversed: reversed),
            attachments: Self.ordered(coverage.attachments, reversed: reversed),
            unmapped: coverage.unmapped,
            dropped: coverage.dropped,
            bundles: coverage.bundles,
            tests: coverage.tests,
            saturated: coverage.saturated,
            files: Self.ordered(coverage.files, reversed: reversed)
        )
    }

    /// The build block `input` saves for the saved `records`: only theirs
    /// timed.
    func build(for input: StoreCase, records: [FunctionRecord]) -> BuildReport {
        let keys = Set(records.map(\.key))
        let reversed = input.listsReversed
        return BuildReport(
            complete: build.complete,
            records: Self.ordered(build.records.filter { keys.contains($0.key) }, reversed: reversed),
            attachments: Self.ordered(build.attachments, reversed: reversed),
            unmapped: build.unmapped,
            dropped: build.dropped,
            totals: build.totals,
            changedFiles: build.changedFiles,
            unparsedTimingLines: build.unparsedTimingLines,
            escapedLines: build.escapedLines,
            otherWarningLines: build.otherWarningLines,
            warningsDropped: build.warningsDropped,
            warningsUnmapped: build.warningsUnmapped,
            pluginWarnings: build.pluginWarnings
        )
    }

    /// The index block `input` saves for the saved `records`: each listed,
    /// in their order.
    func index(for input: StoreCase, records: [FunctionRecord]) -> IndexReport {
        let listed = Dictionary(index.records.map { ($0.key, $0) }) { first, _ in first }
        let reversed = input.listsReversed
        let store = index.store
        return IndexReport(
            store: IndexStoreSummary(
                layout: store.layout,
                counts: store.counts,
                records: store.records,
                occurrences: store.occurrences,
                units: Self.ordered(store.units, reversed: reversed)
            ),
            libraryModules: index.libraryModules,
            records: records.map { record in
                listed[record.key]
                    ?? IndexRecordUSR(key: record.key, usr: nil, usrAccessor: nil, reason: nil, coupling: nil)
            },
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: Self.ordered(index.moduleEdges, reversed: reversed),
            types: Self.ordered(index.types, reversed: reversed),
            familyReferences: Self.ordered(index.familyReferences, reversed: reversed),
            familyTypeReferences: Self.ordered(index.familyTypeReferences, reversed: reversed),
            files: Self.ordered(index.files, reversed: reversed),
            edgeLists: index.edgeLists.map { lists in
                IndexEdgeLists(
                    typeEdges: lists.typeEdges,
                    systemModules: Self.ordered(lists.systemModules, reversed: reversed)
                )
            }
        )
    }

    /// The history `input` saves for the saved `records`: only their
    /// families' histories, the commit log and coupling pairs whole.
    func history(for input: StoreCase, records: [FunctionRecord]) -> HistoryReport {
        let keys = Set(records.map(\.key))
        return HistoryReport(
            commit: history.commit,
            date: history.date,
            windowDays: history.windowDays,
            windowStart: history.windowStart,
            mergeStyle: history.mergeStyle,
            commits: history.commits,
            windowCommits: history.windowCommits,
            commitLog: history.commitLog,
            fixCommits: history.fixCommits,
            revertCommits: history.revertCommits,
            sweepCommits: history.sweepCommits,
            families: Self.ordered(history.families.filter { keys.contains($0.family) }, reversed: input.listsReversed),
            coupling: history.coupling,
            warnings: history.warnings
        )
    }

    /// The dead-code block `input` saves.
    func deadCode(for input: StoreCase) -> DeadCodeReport {
        DeadCodeReport(
            version: deadCode.version,
            runs: deadCode.runs,
            declarations: Self.ordered(deadCode.declarations, reversed: input.listsReversed),
            records: Self.ordered(deadCode.records, reversed: input.listsReversed),
            dropped: deadCode.dropped,
            deadLines: deadCode.deadLines
        )
    }

    /// The mutation results `input` saves: the kept mutants, those a test
    /// killed killed by Unicode names, their records, attachments and
    /// counts worked out again as a scan works them out.
    func mutation(for input: StoreCase) -> MutationReport {
        let kept = mutation.mutants.enumerated().filter { input.keeps(mutant: $0.offset) }.map { position, mutant in
            mutant.killedBy.isEmpty
                ? mutant
                : Self.killed(mutant, by: Self.killers(at: position, from: input.killerOffset))
        }
        let worked = MutationReport(
            collectedAt: mutation.collectedAt,
            complete: mutation.complete,
            listsNotCovered: mutation.listsNotCovered,
            mode: mutation.mode,
            base: mutation.base,
            files: mutation.files,
            runs: mutation.runs,
            suspectTests: mutation.suspectTests,
            mutants: kept
        )
        let reversed = input.listsReversed
        return MutationReport(
            collectedAt: worked.collectedAt,
            complete: worked.complete,
            listsNotCovered: worked.listsNotCovered,
            mode: worked.mode,
            base: worked.base,
            files: Self.ordered(worked.files, reversed: reversed),
            runs: worked.runs,
            suspectTests: worked.suspectTests,
            mutants: Self.ordered(worked.mutants, reversed: reversed),
            records: Self.ordered(worked.records, reversed: reversed),
            attachments: Self.ordered(worked.attachments, reversed: reversed),
            everyMutant: worked.everyMutant,
            dropped: worked.dropped,
            unmapped: worked.unmapped
        )
    }
}
