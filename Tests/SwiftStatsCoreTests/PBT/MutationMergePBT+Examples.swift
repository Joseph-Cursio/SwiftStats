//
//  MutationMergePBT+Examples.swift
//  SwiftStatsCoreTests
//
//  M1's examples for a run that wrote no results file, each calling every
//  shared check: no command (every production path carried with its rows,
//  complete, the base's run copied); one case reaching every outcome
//  without results, a path in neither tree keeping its rows, both
//  reclasses and a respelling; every production path edited (nothing carried, so no run
//  copied); and the spellings and order (`Café.swift` respelled,
//  `Caff.swift` added before it in NFC, a case-only rename, the rows and
//  selection reordered). The examples of runs that wrote a results file
//  are in `MutationMergePBT+ResultExamples`; the meta-tests feeding planted
//  defects to the checks are in `MutationMergePBT+Defects` and
//  `+ResultDefects`.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The case reaching every outcome without results.
    static let everyOutcome = MergeCase.commands(
        tree: [
            .added: .add, .bounds: .edit, .cafe: .respell, .caff: .add, .dormant: .delete, .notes: .add,
            .outside: .add, .signTests: .caseRename, .unused: .rowsOnly
        ],
        held: [
            .boundsTests: .reclass, .normalizeA: .reclass, .normalizeB: .stripHash, .outside: .heldDeleted,
            .scale: .heldUnlisted
        ],
        selected: [.boundsTests, .caff, .signs]
    )
    /// The case in which every production path of the base is edited.
    static let everyProductionEdited = MergeCase.commands(
        tree: [
            .bounds: .edit, .cafe: .edit, .dormant: .edit, .normalizeA: .edit, .normalizeB: .edit, .scale: .edit,
            .signs: .edit, .unused: .edit
        ],
        held: [:],
        selected: []
    )
    /// The case of spellings and order.
    static let spellings = MergeCase(
        tree: [.cafe: .respell, .caff: .add, .signs: .caseRename],
        held: [:],
        selected: [.cafe, .caff, .normalizeTests, .signs],
        results: nil,
        local: MergeGen.largestPick,
        rowKeys: Array((0..<MergeGen.rowKeyCount).reversed()),
        selectionKeys: Array((0..<MergeSlot.allCases.count).reversed())
    )

    /// Whether every check holds for `run` merged as `merged`, `reordered`
    /// and `local`.
    static func checkAll(
        _ run: MergeBase.Run,
        merged: MutationMerge.Merged,
        reordered: MutationMerge.Merged,
        local: MutationMerge.Merged
    ) -> Bool {
        [
            checkOutcome(run.states, report: merged.report),
            checkConservation(run, report: merged.report),
            checkComplete(run.states, results: run.runResults, report: merged.report),
            checkReferences(run, report: merged.report),
            checkTime(run, report: merged.report),
            checkLocality(run, merged: merged.report, local: local.report),
            checkOrder(merged, reordered: reordered)
        ]
        .allSatisfy(\.self)
    }

    @Test("with no command every production path is carried with its rows, the others untested, and complete")
    func noCommand() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(MergeCase.unchanged)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        #expect(merged.report.complete && merged.report.mutants.count == base.report.mutants.count)
        #expect(merged.report.files.count { $0.disposition == .carried } == 8)
        #expect(merged.notes == ["merged: 0 files retested since 37124375f4, 8 carried"])
        #expect(merged.report.runs.map(\.carriedFrom) == [run.base.source])
        #expect(run.base.report.runs.count == 1 && run.base.report.suspectTests.isEmpty)
    }

    @Test("""
        one case reaches every outcome without results: deleted, unlisted, unresolved, carried, untested, an \
        unlisted path staying so, a path in neither tree keeping its rows, both reclasses and a respelling
        """)
    func everyOutcomeWithoutResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyOutcome)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let labels = MergeGen.labels(of: Self.everyOutcome, in: run)
        let reachable = MergeGen.required.filter { MergeGen.resultsOnly.contains($0) == false }
        #expect(reachable.allSatisfy { labels.contains($0) || $0 == MergeGen.completeWithout })
        #expect(labels.contains(MergeGen.staysUnlisted) && labels.contains(MergeGen.hashless))
        #expect(merged.report.complete == false)
        #expect(merged.report.mutants.contains { $0.path == MergeSlot.unused.path })
        #expect(run.base.report.mutants.contains { $0.path == MergeSlot.boundsTests.path })
        #expect(merged.report.mutants.contains { $0.path == MergeSlot.boundsTests.path } == false)
    }

    @Test("with every production path edited nothing is carried, so the merge copies no run of the base")
    func nothingCarried() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyProductionEdited)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        #expect(merged.report.runs.isEmpty && merged.report.mutants.isEmpty)
        #expect(merged.report.files.count { $0.disposition == .unresolved } == 8)
    }

    @Test("""
        a respelled path keeps its new spelling, an added path sorts before it in NFC, a case-only rename deletes \
        the old spelling, and reordered rows and selection give the same report
        """)
    func spellingsAndOrder() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.spellings)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let paths = merged.report.files.map { Array($0.path.utf8) }
        let cafe = paths.firstIndex(of: Array(MergeSlot.precomposedCafe.utf8))
        let caff = paths.firstIndex(of: Array(MergeSlot.caff.path.utf8))
        #expect(cafe != nil && caff != nil && caff ?? 0 < cafe ?? 0)
        #expect(run.reordered.report.mutants != run.base.report.mutants)
        #expect(run.reorderedChanges.selection != run.changes.selection)
    }
}
