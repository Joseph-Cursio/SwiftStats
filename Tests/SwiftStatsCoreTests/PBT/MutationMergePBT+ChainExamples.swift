//
//  MutationMergePBT+ChainExamples.swift
//  SwiftStatsCoreTests
//
//  M1's chain examples (step 25c), each run checked with every shared
//  check and, when its merge is complete, merged again onto its own merge:
//  a run retesting one path and choosing another, then a run selecting
//  every other production path, so the second merge drops the full run's
//  copy and renumbers the first run's (as `MutationMergeChainTests`'
//  `laterRunKept` does by hand); and three runs, the first deleting a test
//  file and editing a selected production path, the second retesting that
//  path and an added one, the third changing nothing, so the bases list a
//  deleted path, hold an unlisted one and hold two runs, one of them a
//  copy copied again; and a run choosing one path alone, then a run
//  changing nothing, so the second merge copies a run that only an entry
//  names; and a run holding a path as rows only, then a run adding it back
//  with no results file, so the second merge drops the rows of a path the
//  new tree holds.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The production paths of the base other than `Bounds.swift` and
    /// `Scale.swift`.
    static let otherProduction: Set<MergeSlot> = [.cafe, .dormant, .normalizeA, .normalizeB, .signs, .unused]
    /// A run retesting `Bounds.swift` and choosing `Scale.swift`, with
    /// complete results, then a run that wrote none selecting every other
    /// production path.
    static let renumbering = MergeChain(links: [
        MergeCase.commands(
            tree: [:],
            held: [:],
            selected: [],
            results: MergeCase.Results(complete: true, commands: [.bounds: .retest, .scale: .choose])
        ),
        MergeCase.commands(tree: [:], held: [:], selected: otherProduction)
    ])
    /// A run that wrote no results file deleting `SignTests.swift` and
    /// editing `Signs.swift`, which its selection holds; then one editing
    /// `Signs.swift` again and adding `Caff.swift`, retesting the first by
    /// a mutant line and the second by a not-covered mutant, with complete
    /// results; then one changing nothing.
    static let threeRuns = MergeChain(links: [
        MergeCase.commands(tree: [.signTests: .delete, .signs: .edit], held: [:], selected: [.signs]),
        MergeCase.commands(
            tree: [.signs: .edit, .caff: .add],
            held: [:],
            selected: [],
            results: MergeCase.Results(complete: true, commands: [.signs: .retest, .caff: .retestUncovered])
        ),
        MergeCase.unchanged
    ])
    /// A run choosing `Scale.swift` alone, with complete results, so
    /// only its entry names the run; then one changing nothing.
    static let entryOnly = MergeChain(links: [
        MergeCase.commands(
            tree: [:],
            held: [:],
            selected: [],
            results: MergeCase.Results(complete: true, commands: [.scale: .choose])
        ),
        MergeCase.unchanged
    ])

    /// A run holding `Bounds.swift` as rows only (gone from its tree, its
    /// rows kept with no entry), then a run adding it back, neither
    /// writing a results file.
    static let rowsAddedBack = MergeChain(links: [
        MergeCase.commands(tree: [.bounds: .rowsOnly], held: [:], selected: []),
        MergeCase.commands(tree: [.bounds: .add], held: [:], selected: [])
    ])

    /// Every postcondition of run `index` of a chain, applied as `run` and
    /// merged as `merged`, the other merges made through `mapper`: the
    /// shared checks, and idempotence when the merge is complete, merging
    /// the run again onto its own merge, a snapshot at the commit the run
    /// tested.
    static func checkChained(_ run: MergeBase.Run, merged: MutationMerge.Merged, index: Int, mapper: MutationMapper)
        -> Bool {
        let snapshot = MergeBase.base(merged.report, at: MergeBase.commit(ofRun: index))
        let again = merged.report.complete
            ? MutationMerge(base: snapshot, mapper: mapper, changes: run.changes)
                .merged(results: run.results, run: run.record, suspects: run.suspects)
            : nil
        return checkRun(
            run,
            merged: merged,
            reordered: reordered(run, mapper: mapper),
            local: local(run, mapper: mapper),
            again: again.map { (report: $0.report, source: snapshot.source) }
        )
    }

    /// The entry `report` gives `slot`'s path, by NFC.
    static func entry(of slot: MergeSlot, in report: MutationReport) -> MutationFile? {
        entries(of: report.files)[MergeModel.normal(slot.path)]
    }

    @Test("""
        a run retesting one path and choosing another, then a run selecting every other production path: the \
        second merge drops the full run's copy and renumbers the first run's 0, naming the merged base, its rows, \
        entries and suspect test with it, and merging either run again changes nothing but what names the base
        """)
    func renumberedChain() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.renumbering.links[0])
        let once = MutationMerge(base: first.base, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
        let second = try base.applying(Self.renumbering.links[1], run: 1, after: first, merged: once.report)
        let twice = MutationMerge(base: second.base, mapper: base.mapper, changes: second.changes)
            .merged(results: second.results, run: second.record, suspects: second.suspects)

        #expect(Self.checkChained(first, merged: once, index: 0, mapper: base.mapper))
        #expect(Self.checkChained(second, merged: twice, index: 1, mapper: base.mapper))
        #expect(once.report.runs.map(\.ordinal) == [0, 1] && once.report.suspectTests.map(\.run) == [1])
        let report = twice.report
        #expect(report.complete && report.runs.map(\.commit) == [MergeBase.runCommit])
        #expect(report.runs.map(\.ordinal) == [0] && report.runs.first?.carriedFrom == second.base.source)
        #expect(report.suspectTests.map { "\($0.name) \($0.run)" } == ["flaky() 0"])
        #expect(report.mutants.isEmpty == false)
        #expect(report.mutants.allSatisfy { $0.run == 0 && $0.carried && $0.path == MergeSlot.bounds.path })
        #expect([MergeSlot.bounds, .scale].allSatisfy { Self.entry(of: $0, in: report)?.run == 0 })
        #expect(Self.otherProduction.allSatisfy { Self.entry(of: $0, in: report)?.disposition == .unlisted })
        let labels = ChainGen.labels(ofRun: 1, in: second, merged: report)
        let reached = [ChainGen.runRenumbered, ChainGen.suspectRenumbered, ChainGen.runDropped, ChainGen.againWithout]
        #expect(reached.allSatisfy(labels.contains))
    }

    @Test("""
        three runs: the first deletes a test file and unlists an edited path, the second retests that path and an \
        added one, the third changes nothing; each merge meets every postcondition, a deleted entry leaves the \
        base's tree, and the third keeps the full run's copy, copied again, beside the second run's
        """)
    func threeRunChain() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.threeRuns.links[0])
        let one = MutationMerge(base: first.base, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
        let second = try base.applying(Self.threeRuns.links[1], run: 1, after: first, merged: one.report)
        let two = MutationMerge(base: second.base, mapper: base.mapper, changes: second.changes)
            .merged(results: second.results, run: second.record, suspects: second.suspects)
        let third = try base.applying(Self.threeRuns.links[2], run: 2, after: second, merged: two.report)
        let three = MutationMerge(base: third.base, mapper: base.mapper, changes: third.changes)
            .merged(results: third.results, run: third.record, suspects: third.suspects)

        #expect(Self.checkChained(first, merged: one, index: 0, mapper: base.mapper))
        #expect(Self.checkChained(second, merged: two, index: 1, mapper: base.mapper))
        #expect(Self.checkChained(third, merged: three, index: 2, mapper: base.mapper))
        let deleted = Self.entry(of: .signTests, in: one.report)
        #expect(deleted?.disposition == .deleted && deleted?.changedTest == true)
        #expect(Self.entry(of: .signs, in: one.report)?.disposition == .unlisted)
        #expect(Self.entry(of: .signTests, in: two.report) == nil)
        #expect([MergeSlot.signs, .caff].allSatisfy { Self.entry(of: $0, in: two.report)?.run == 1 })
        #expect(two.report.runs.map(\.commit) == ["c1", MergeBase.commit(ofRun: 1)])
        #expect(three.report.runs.map(\.carriedFrom) == [third.base.source, third.base.source])
        #expect(three.report.runs.map(\.commit) == ["c1", MergeBase.commit(ofRun: 1)])
        #expect([MergeSlot.signs, .caff].allSatisfy { Self.entry(of: $0, in: three.report)?.disposition == .carried })
        #expect(three.report.suspectTests.map { "\($0.name) \($0.run)" } == ["flaky2() 1"])
        let labels = ChainGen.labels(ofRun: 2, in: third, merged: three.report)
        let reached = [ChainGen.thirdRun, ChainGen.severalRuns, ChainGen.copiedAgain, ChainGen.later(.carried)]
        #expect(reached.allSatisfy(labels.contains))
        #expect(ChainGen.labels(ofRun: 1, in: second, merged: two.report).contains(ChainGen.baseDeleted))
    }

    @Test("""
        a run holding a path as rows only, then a run adding it back with no results file: the first merge keeps \
        the path's rows with no entry, the second keeps none of them, the path unresolved, and each merge meets \
        every postcondition
        """)
    func rowsOnlyAddedBack() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.rowsAddedBack.links[0])
        let one = MutationMerge(base: first.base, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
        let second = try base.applying(Self.rowsAddedBack.links[1], run: 1, after: first, merged: one.report)
        let two = MutationMerge(base: second.base, mapper: base.mapper, changes: second.changes)
            .merged(results: second.results, run: second.record, suspects: second.suspects)
        let bounds = MergeModel.normal(MergeSlot.bounds.path)
        let holdsBounds = { (report: MutationReport) in
            report.mutants.contains { MergeModel.normal($0.path) == bounds }
        }

        #expect(Self.checkChained(first, merged: one, index: 0, mapper: base.mapper))
        #expect(Self.checkChained(second, merged: two, index: 1, mapper: base.mapper))
        #expect(Self.checkConservation(second, report: two.report))
        #expect(holdsBounds(one.report) && Self.entry(of: .bounds, in: one.report) == nil)
        #expect(holdsBounds(two.report) == false)
        #expect(Self.entry(of: .bounds, in: two.report)?.disposition == .unresolved)
        #expect(ChainGen.labels(ofRun: 1, in: second, merged: two.report).contains(ChainGen.rowsAddedBack))
    }

    @Test("""
        a run choosing one path alone, then a run changing nothing: the second merge copies the first run, which \
        only the chosen path's carried entry names, beside the full run's copy, and each merge meets every \
        postcondition
        """)
    func entryOnlyChain() throws {
        let base = try MergeBase.shared()
        let first = try base.applying(Self.entryOnly.links[0])
        let once = MutationMerge(base: first.base, mapper: base.mapper, changes: first.changes)
            .merged(results: first.results, run: first.record, suspects: first.suspects)
        let second = try base.applying(Self.entryOnly.links[1], run: 1, after: first, merged: once.report)
        let twice = MutationMerge(base: second.base, mapper: base.mapper, changes: second.changes)
            .merged(results: second.results, run: second.record, suspects: second.suspects)

        #expect(Self.checkChained(first, merged: once, index: 0, mapper: base.mapper))
        #expect(Self.checkChained(second, merged: twice, index: 1, mapper: base.mapper))
        #expect(once.report.mutants.allSatisfy { $0.run == 0 && $0.path != MergeSlot.scale.path })
        let report = twice.report
        #expect(report.complete && report.runs.map(\.commit) == ["c1", MergeBase.runCommit])
        #expect(report.runs.map(\.ordinal) == [0, 1])
        #expect(report.mutants.allSatisfy { $0.run == 0 })
        let scale = Self.entry(of: .scale, in: report)
        #expect(scale?.disposition == .carried && scale?.run == 1)
    }
}
