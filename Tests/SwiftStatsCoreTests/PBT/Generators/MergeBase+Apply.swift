//
//  MergeBase+Apply.swift
//  SwiftStatsCoreTests
//
//  An M1 case applied to the base (test design §5.2): the base's files and
//  rows as its held commands leave them, the new tree and SwiftMutator's
//  selection as its tree commands and selection make them, the same base
//  with its rows reordered and the selection reordered by the case's keys,
//  the new tree with the locality check's path edited again, and what the
//  model says of each path in both trees. The new tree is the copy's own
//  hashes when the run wrote no results file, and otherwise its results
//  file's header's (`MergeBase+Results`), the copy's tree then empty, as
//  `MutationChanges` holds it.
//

import Foundation
@testable import SwiftStatsCore

extension MergeBase {
    /// One case applied: the merge's inputs and the model's states.
    struct Run: Sendable {
        /// Places mutants on the measured fixture, as the merge places the
        /// rows it carries.
        let mapper: MutationMapper
        /// The base, its rows in report order.
        let base: MutationBase
        /// The same base, its rows ordered by the case's keys.
        let reordered: MutationBase
        /// The new tree and the selection, sorted.
        let changes: MutationChanges
        /// The same, the selection ordered by the case's keys.
        let reorderedChanges: MutationChanges
        /// The new tree with `localPath` edited again, and the selection.
        let localChanges: MutationChanges
        /// The NFC spelling of the path the locality check edits; nil when
        /// the new tree holds no Swift path.
        let localPath: String?
        /// What the model knows of each path, by NFC spelling.
        let states: [String: MergeModel.PathState]
        /// The same, with `localPath` edited again.
        let localStates: [String: MergeModel.PathState]
        /// The new tree, whichever input holds it.
        let tree: [String: String]
        /// The run's results file, read; nil when it wrote none.
        let results: MutationResults?
        /// The same with `localPath` edited again in its tree.
        let localResults: MutationResults?
        /// The run's record; nil when it wrote no results file.
        let record: MutationRunRecord?
        /// The report that judged its kills.
        let suspects: SuspectReport
        /// The keys of its mutants, tested or not covered.
        let fresh: [MutantKey]
        /// What the model knows of its results; nil when it wrote none.
        let runResults: MergeModel.RunResults?

        /// Whether a base row the merge keeps (`MergeModel.keepsRows`)
        /// holds a placement other than the one `mapper` gives its key, file
        /// hash and mutated code on this scan's records, so placing it again
        /// changes it.
        var placesKeptRowAnew: Bool {
            base.report.mutants.contains { mutant in
                guard states[MergeModel.normal(mutant.path)].map(MergeModel.keepsRows) == true else {
                    return false
                }
                var anchorings: [String: MutantAnchoring] = [:]
                let placed = mapper.place(
                    mutant.key,
                    fileSHA256: mutant.fileSHA256,
                    after: mutant.after,
                    anchorings: &anchorings
                )
                let held = MutationMapper.Placed(
                    place: mutant.place,
                    owner: mutant.owner,
                    reason: mutant.reason,
                    anchor: mutant.anchor
                )
                return placed != held
            }
        }
    }

    /// The base's files and rows, the new tree and the selection, as a
    /// case's commands leave them.
    private struct Inputs {
        /// The base's files.
        var files: [MutationFile] = []
        /// The base's rows.
        var rows: [Mutant] = []
        /// The new tree.
        var tree: [String: String] = [:]
        /// The selection, in path order.
        var selection: [String] = []
    }

    /// A path of the new tree, as the tree spells it and in NFC.
    private struct Spelled {
        /// As the tree spells it.
        let spelling: String
        /// In NFC.
        let normal: String
    }

    /// `report` with its rows ordered by `keys`.
    private static func reordering(_ report: MutationReport, by keys: [Int]) -> MutationReport {
        MutationReport(
            collectedAt: report.collectedAt,
            complete: report.complete,
            listsNotCovered: report.listsNotCovered,
            mode: report.mode,
            base: report.base,
            files: report.files,
            runs: report.runs,
            suspectTests: report.suspectTests,
            mutants: MergeCase.ordered(report.mutants, by: keys),
            records: report.records,
            attachments: report.attachments,
            everyMutant: report.everyMutant,
            dropped: report.dropped,
            unmapped: report.unmapped
        )
    }

    /// `states` with the path whose NFC spelling is `path` given the
    /// locality hash in the new tree, as `MergeModel.states` would give it
    /// for that tree.
    private static func editing(
        _ states: [String: MergeModel.PathState],
        at path: String
    ) -> [String: MergeModel.PathState] {
        var edited = states
        if let state = states[path], let current = state.current {
            edited[path] = MergeModel.PathState(
                listed: state.listed,
                listedClass: state.listedClass,
                rows: state.rows,
                hashlessRows: state.hashlessRows,
                current: MergeModel.Current(spelling: current.spelling, sha256: localHash),
                currentClass: state.currentClass,
                selected: state.selected,
                chosen: state.chosen,
                fresh: state.fresh,
                ranWithResults: state.ranWithResults
            )
        }
        return edited
    }

    /// The Swift path of `tree` that `input` picks for the locality check:
    /// its pick modulo how many there are, in NFC byte order; nil when
    /// there are none.
    private static func localPath(of input: MergeCase, in tree: [String: String]) -> Spelled? {
        let paths = tree.keys
            .filter { $0.hasSuffix(MergeModel.swiftSuffix) }
            .map { Spelled(spelling: $0, normal: MergeModel.normal($0)) }
            .sorted { Array($0.normal.utf8).lexicographicallyPrecedes(Array($1.normal.utf8)) }
        guard paths.isEmpty == false else {
            return nil
        }
        return paths[input.local % paths.count]
    }

    /// The base's entry `file` and its rows `rows` as `command` leaves
    /// them, `template` being a row of the base's run: held unlisted, with
    /// no rows; reclassed, a tested file held untested with its rows, any
    /// other held tested by `template`'s run with one row, a copy of
    /// `template` moved to it with its hash (as a base that tested it
    /// would hold it, so the rows an unchanged path moved out of production
    /// must lose are there to lose); held untested with that one row; one
    /// row's hash stripped.
    private static func held(
        _ file: MutationFile,
        rows: [Mutant],
        command: MergeSlot.HeldCommand?,
        template: Mutant?
    ) -> (MutationFile, [Mutant]) {
        let (path, hash) = (file.path, file.sha256)
        switch command {
        case nil, .heldDeleted:
            return (file, rows)

        case .heldUnlisted:
            return (MutationFile(path: path, sha256: hash, disposition: .unlisted, changedTest: false, run: nil), [])

        case .reclass:
            guard file.disposition == .tested else {
                let moved = template.map { copy($0, path: path, fileSHA256: hash) }
                let run = moved?.run
                let entry = MutationFile(path: path, sha256: hash, disposition: .tested, changedTest: false, run: run)
                return (entry, [moved].compactMap(\.self))
            }
            return (MutationFile(path: path, sha256: hash, disposition: .untested, changedTest: false, run: nil), rows)

        case .heldRows:
            let moved = template.map { copy($0, path: path, fileSHA256: hash) }
            let entry = MutationFile(path: path, sha256: hash, disposition: .untested, changedTest: false, run: nil)
            return (entry, [moved].compactMap(\.self))

        case .stripHash:
            return (file, rows.enumerated().map { index, row in index == 0 ? hashless(row) : row })
        }
    }

    /// `input` applied to the base; throws when its results file doesn't
    /// read.
    func applying(_ input: MergeCase) throws -> Run {
        var inputs = Inputs()
        for slot in MergeSlot.allCases {
            apply(slot, of: input, to: &inputs)
        }
        let held = MappingHarness.rebuilt(report, complete: true, files: inputs.files, mutants: inputs.rows)
        return try assembled(
            Self.base(held, at: Self.commit),
            input: input,
            tree: inputs.tree,
            selection: inputs.selection
        ) { results, tree, localTree in
            try self.written(results, of: input, tree: tree, localTree: localTree)
        }
    }

    /// The run of `input` over the base snapshot `snapshot`, the new tree
    /// being `tree` and the selection `selection` (in path order): the
    /// locality path `input` picks in `tree`, the run's results file, when
    /// it wrote one, as `write` writes it over the new tree and over the
    /// tree with that path edited again, and what the model says of each
    /// path; throws when the results file doesn't read.
    func assembled(
        _ snapshot: MutationBase,
        input: MergeCase,
        tree: [String: String],
        selection: [String],
        write: (MergeCase.Results, [String: String], [String: String]) throws -> Written
    ) throws -> Run {
        let held = snapshot.report
        let sorted = selection.sorted()
        let local = Self.localPath(of: input, in: tree)
        var localTree = tree
        if let local {
            localTree[local.spelling] = Self.localHash
        }
        let written = try input.results.map { results in try write(results, tree, localTree) }
        let copyTree = written == nil ? tree : [:]
        let changes = MutationChanges(selection: sorted, tree: copyTree)
        let states = MergeModel.states(
            files: held.files,
            rows: held.mutants,
            changes: changes,
            targets: MappingHarness.mutationTargets,
            results: written?.model
        )
        return Run(
            mapper: mapper,
            base: snapshot,
            reordered: Self.base(Self.reordering(held, by: input.rowKeys), at: snapshot.commit),
            changes: changes,
            reorderedChanges: MutationChanges(
                selection: MergeCase.ordered(selection, by: input.selectionKeys),
                tree: copyTree
            ),
            localChanges: MutationChanges(selection: sorted, tree: written == nil ? localTree : [:]),
            localPath: local?.normal,
            states: states,
            localStates: local.map { Self.editing(states, at: $0.normal) } ?? states,
            tree: tree,
            results: written?.results,
            localResults: written?.localResults,
            record: written?.record,
            suspects: written?.suspects ?? .unjudged,
            fresh: written?.fresh ?? [],
            runResults: written?.model
        )
    }

    /// `slot`'s commands in `input` applied to `inputs`.
    private func apply(_ slot: MergeSlot, of input: MergeCase, to inputs: inout Inputs) {
        let command = input.tree[slot]
        if input.selected.contains(slot) {
            inputs.selection.append(slot.resultSpelling(after: command))
        }
        guard let file = file(of: slot), let hash = file.sha256 else {
            applyFresh(slot, of: input, to: &inputs)
            return
        }
        let template = report.mutants.first
        let (entry, rows) = Self.held(file, rows: rows(of: slot), command: input.held[slot], template: template)
        inputs.rows += rows
        switch command {
        case nil, .add:
            inputs.tree[slot.path] = hash

        case .caseRename:
            inputs.tree[slot.caseRenamed] = hash

        case .delete:
            break

        case .edit:
            inputs.tree[slot.path] = Self.editedHash

        case .respell:
            inputs.tree[MergeSlot.precomposedCafe] = hash

        case .rowsOnly:
            return
        }
        inputs.files.append(entry)
    }

    /// The commands in `input` of `slot`, a path the base lacks, applied to
    /// `inputs`: listed deleted, added.
    private func applyFresh(_ slot: MergeSlot, of input: MergeCase, to inputs: inout Inputs) {
        if input.held[slot] == .heldDeleted {
            let isTest = MergeModel.pathClass(slot.path, targets: MappingHarness.mutationTargets) == .test
            inputs.files.append(
                MutationFile(path: slot.path, sha256: nil, disposition: .deleted, changedTest: isTest, run: nil)
            )
        }
        if input.tree[slot] == .add {
            inputs.tree[slot.path] = Self.addedHash
        }
    }
}
