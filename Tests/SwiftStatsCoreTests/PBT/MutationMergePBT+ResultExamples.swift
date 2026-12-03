//
//  MutationMergePBT+ResultExamples.swift
//  SwiftStatsCoreTests
//
//  M1's examples for a run that wrote a results file (step 25b), each
//  calling every shared check: one case retesting paths each way (a mutant
//  line on an unchanged path, on `Café.swift` by its precomposed spelling
//  and on an added path, a not-covered mutant, a production path chosen
//  alone) beside a chosen test path, a chosen test path the base held
//  with a row (kept, carried, since choosing retests production paths
//  only), a selected production path carried rather than unlisted, and an
//  unresolved edit; and every production path
//  edited and retested by incomplete results, so nothing is unresolved,
//  the merge is incomplete, no base run is copied and the run's own is
//  numbered 0; and two production paths held as rows only, one of them
//  retested by a mutant line (its base rows dropped for the run's) and the
//  other keeping its rows. Two more pin the merge itself on the two rules
//  `MutationMerge.swift`'s header settled on 2026-12-02, in states
//  `MergeSlot`'s assumed bounds keep the generator from drawing: a test
//  path held untested with a row, which the run has a mutant line in, is
//  retested and listed untested, the run's row replacing the base's; and,
//  with no results file, one whose base row has no file hash keeps none
//  of its rows.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The case retesting paths each way, with complete results.
    static let everyRetest = MergeCase.commands(
        tree: [.caff: .add, .normalizeB: .edit, .signTests: .caseRename],
        held: [.scaleTests: .heldRows],
        selected: [.signs],
        results: MergeCase.Results(
            complete: true,
            commands: [
                .bounds: .retest, .cafe: .retest, .caff: .retest, .normalizeA: .retestUncovered, .scale: .choose,
                .scaleTests: .choose, .signTests: .choose
            ]
        )
    )
    /// The case of two production paths held as rows only, one retested by
    /// a mutant line, with complete results.
    static let rowsOnlyRetested = MergeCase.commands(
        tree: [.dormant: .rowsOnly, .unused: .rowsOnly],
        held: [:],
        selected: [],
        results: MergeCase.Results(complete: true, commands: [.unused: .retest])
    )
    /// The case of an unchanged test path the base held untested with one
    /// row of its hash, which the run has a mutant line in, with complete
    /// results: a fresh result off a production path, beyond
    /// `MergeSlot.resultCommands`' assumed bound.
    static let freshTestPath = MergeCase.commands(
        tree: [:],
        held: [.scaleTests: .heldRows],
        selected: [],
        results: MergeCase.Results(complete: true, commands: [.scaleTests: .retest])
    )
    /// The case of an unchanged test path the base held untested with one
    /// row of its hash, with no results file; `strippingHashes` strips the
    /// row's hash.
    static let heldTestRow = MergeCase.commands(tree: [:], held: [.scaleTests: .heldRows], selected: [])
    /// The paths the base holds as production.
    static let productionPaths: [MergeSlot] = [
        .bounds, .cafe, .dormant, .normalizeA, .normalizeB, .scale, .signs, .unused
    ]
    /// The case in which every production path of the base is edited and
    /// retested, with incomplete results.
    static let everyProductionRetested = MergeCase.commands(
        tree: Dictionary(uniqueKeysWithValues: productionPaths.map { ($0, MergeSlot.TreeCommand.edit) }),
        held: [:],
        selected: [],
        results: MergeCase.Results(
            complete: false,
            commands: Dictionary(uniqueKeysWithValues: productionPaths.map { ($0, MergeSlot.ResultCommand.retest) })
        )
    )

    /// `input` applied to `base`, the base's rows of `slot` then stripped of
    /// their file hash: what no `HeldCommand` gives a path that isn't
    /// production (`MergeSlot.heldCommands`' assumed bound).
    static func strippingHashes(of slot: MergeSlot, in input: MergeCase, base: MergeBase) throws -> MergeBase.Run {
        let held = try base.applying(input)
        let report = held.base.report
        let rows = report.mutants.map { mutant in mutant.path == slot.path ? MergeBase.hashless(mutant) : mutant }
        let stripped = MappingHarness.rebuilt(report, complete: true, files: report.files, mutants: rows)
        return try base.assembled(
            MergeBase.base(stripped, at: held.base.commit),
            input: input,
            tree: held.tree,
            selection: held.changes.selection
        ) { results, tree, localTree in
            try base.written(results, of: input, tree: tree, localTree: localTree)
        }
    }

    @Test("""
        with a results file a production path is retested by a mutant line, a not-covered mutant or being chosen, \
        even unchanged; a chosen test path isn't, keeping its row, a selected production path is carried, not \
        unlisted, and the run's rows and record come after the base's copied run
        """)
    func everyRetestWithResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyRetest)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let labels = MergeGen.labels(of: Self.everyRetest, in: run)
        let unreached = [MergeGen.incompleteResults, MergeGen.completeWith]
        #expect(MergeGen.resultsOnly.allSatisfy { labels.contains($0) || unreached.contains($0) })
        let files = Self.entries(of: merged.report.files)
        let retested: [MergeSlot] = [.bounds, .cafe, .caff, .normalizeA, .scale]
        #expect(retested.allSatisfy { files[MergeModel.normal($0.path)]?.disposition == .tested })
        #expect(retested.allSatisfy { files[MergeModel.normal($0.path)]?.run == 1 })
        #expect(files[MergeSlot.signs.path]?.disposition == .carried)
        #expect(files[MergeSlot.signTests.caseRenamed]?.disposition == .untested)
        #expect(files[MergeSlot.scaleTests.path]?.disposition == .untested)
        #expect(merged.report.mutants.contains { $0.path == MergeSlot.scaleTests.path && $0.carried })
        #expect(merged.report.complete == false && merged.report.runs.map(\.carriedFrom) == [run.base.source, nil])
        #expect(merged.report.mutants.filter { $0.carried == false }.count == 4)
        #expect(merged.report.suspectTests.map(\.run) == [1])
        #expect(merged.notes.first == "merged: 5 files retested since 37124375f4, 3 carried")
    }

    @Test("""
        with every production path edited and retested by incomplete results nothing is unresolved, yet the merge is \
        incomplete; no base run is copied, and the run's own is numbered 0, its rows and suspect test with it
        """)
    func incompleteResultsRetestingEverything() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyProductionRetested)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        #expect(MergeGen.labels(of: Self.everyProductionRetested, in: run).contains(MergeGen.incompleteResults))
        #expect(merged.report.files.contains { $0.disposition == .unresolved } == false)
        #expect(merged.report.complete == false && run.results?.complete == false)
        #expect(merged.report.runs.map(\.ordinal) == [0] && merged.report.runs.first?.carriedFrom == nil)
        #expect(merged.report.mutants.count == 8)
        #expect(merged.report.mutants.allSatisfy { $0.run == 0 && $0.carried == false })
        #expect(merged.report.suspectTests.map(\.run) == [0])
    }

    @Test("""
        a path in neither tree that the run has a mutant in keeps none of its base rows, only the run's, and has no \
        entry; one the run has no mutant in keeps its rows, carried
        """)
    func rowsOnlyRetestedWithResults() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.rowsOnlyRetested)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let labels = MergeGen.labels(of: Self.rowsOnlyRetested, in: run)
        #expect(labels.contains(MergeGen.freshRowsOnly) && labels.contains(MergeGen.rowsOnly))
        let unused = merged.report.mutants.filter { $0.path == MergeSlot.unused.path }
        #expect(unused.count == 1 && unused.allSatisfy { $0.carried == false && $0.run == 1 })
        let dormant = merged.report.mutants.filter { $0.path == MergeSlot.dormant.path }
        #expect(dormant.count == MergeBase.rowsPerFile && dormant.allSatisfy(\.carried))
        let paths = Set(merged.report.files.map(\.path))
        #expect(paths.contains(MergeSlot.unused.path) == false && paths.contains(MergeSlot.dormant.path) == false)
    }

    @Test("""
        with a results file an unchanged test path the base held untested with a row, which the run has a mutant \
        line in, is retested and listed untested: the base's row is dropped and the run's kept (MutationMerge's \
        header as amended on 2026-12-02)
        """)
    func freshTestPathRetested() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.freshTestPath)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let path = MergeSlot.scaleTests.path
        #expect(run.base.report.mutants.contains { $0.path == path && $0.fileSHA256 != nil })
        #expect(Self.entries(of: merged.report.files)[path]?.disposition == .untested)
        let rows = merged.report.mutants.filter { $0.path == path }
        #expect(rows.count == 1 && rows.allSatisfy { $0.carried == false && $0.run == 1 })
    }

    @Test("""
        an unchanged test path the base held untested whose row has no file hash is untested and keeps none of its \
        rows, where one whose row has its hash keeps it (MutationMerge's header as amended on 2026-12-02)
        """)
    func hashlessTestRowDropped() throws {
        let base = try MergeBase.shared()
        let run = try Self.strippingHashes(of: .scaleTests, in: Self.heldTestRow, base: base)
        let merged = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
            .merged(results: run.results, run: run.record, suspects: run.suspects)
        let reordered = Self.reordered(run, mapper: base.mapper)
        let local = Self.local(run, mapper: base.mapper)
        let hashful = try base.applying(Self.heldTestRow)
        let carried = MutationMerge(base: hashful.base, mapper: base.mapper, changes: hashful.changes)
            .merged(results: nil, run: nil, suspects: .unjudged)

        #expect(Self.checkAll(run, merged: merged, reordered: reordered, local: local))
        let path = MergeSlot.scaleTests.path
        #expect(run.base.report.mutants.contains { $0.path == path && $0.fileSHA256 == nil })
        #expect(Self.entries(of: merged.report.files)[path]?.disposition == .untested)
        #expect(merged.report.mutants.contains { $0.path == path } == false)
        #expect(carried.report.mutants.contains { $0.path == path && $0.carried })
    }
}
