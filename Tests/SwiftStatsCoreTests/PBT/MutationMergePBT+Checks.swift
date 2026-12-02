//
//  MutationMergePBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M1's postconditions (test design §5.2), each a check the property, its
//  examples and the planted-defect meta-tests share: every path's entry is
//  the model's (outcome); every path of the base's tree and the new tree
//  has one entry, and the rows kept are exactly the base rows of carried
//  paths and of paths in neither tree (conservation); the results are
//  complete exactly when no path is unresolved (the biconditional); the
//  runs are the base's that a kept row or a carried entry names, numbered
//  from 0, naming the base, and every row, entry and suspect test names
//  its run by the new number (referential integrity); one more edit
//  changes only the edited path's disposition (locality); and reordering
//  the base's rows and the selection changes nothing, the files in NFC
//  order (stated order). Each returns whether its law held and records an
//  issue for each way it didn't.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// The entries of `files` by NFC spelling, the first of each.
    static func entries(of files: [MutationFile]) -> [String: MutationFile] {
        Dictionary(files.map { (MergeModel.normal($0.path), $0) }) { first, _ in first }
    }

    /// A row as conservation compares it: its key, its path in NFC.
    static func identity(of mutant: Mutant) -> String {
        "\(MergeModel.normal(mutant.path)):\(mutant.line):\(mutant.column)#\(mutant.occurrence) \(mutant.operatorID)"
    }

    /// Outcome: each path of `states` that has an entry has exactly the
    /// model's in `report` (disposition, mark, and spelling by its bytes),
    /// and `report` has no entry the model lacks.
    static func checkOutcome(_ states: [String: MergeModel.PathState], report: MutationReport) -> Bool {
        let actual = entries(of: report.files)
        var held = true
        for (path, state) in states {
            let expected = MergeModel.entry(of: state)
            let file = actual[path]
            let entry = file.map { file in
                MergeModel.Entry(spelling: file.path, disposition: file.disposition, marked: file.changedTest)
            }
            let sameSpelling = Array(entry?.spelling.utf8 ?? "".utf8) == Array(expected?.spelling.utf8 ?? "".utf8)
            if entry != expected || sameSpelling == false {
                held = false
                Issue.record("""
                    outcome: \(PBTTrace.ascii(path)) has \(entry?.testDescription ?? "no entry"), the model \
                    \(expected?.testDescription ?? "none")
                    """)
            }
        }
        let unknown = actual.keys.filter { states[$0].flatMap(MergeModel.entry) == nil }
        #expect(unknown.isEmpty, "outcome: entries the model lacks: \(unknown.map(PBTTrace.ascii))")
        return held && unknown.isEmpty
    }

    /// Conservation: `report` has one entry per path of `run`'s base tree
    /// (its files neither listed deleted nor without a hash) and new tree
    /// (its Swift files), in NFC; its rows are exactly the base's rows of
    /// the paths the model keeps rows for (carried, or in neither tree),
    /// each marked carried.
    static func checkConservation(_ run: MergeBase.Run, report: MutationReport) -> Bool {
        let listed = run.base.report.files.filter { $0.disposition != .deleted && $0.sha256 != nil }.map(\.path)
        let swift = run.changes.tree.keys.filter { $0.hasSuffix(MergeModel.swiftSuffix) }
        let paths = Set((listed + swift).map(MergeModel.normal))
        let entries = report.files.map { MergeModel.normal($0.path) }
        let onceEach = entries.count == Set(entries).count && Set(entries) == paths
        #expect(
            onceEach,
            "conservation: entries \(entries.map(PBTTrace.ascii)), paths \(paths.sorted().map(PBTTrace.ascii))"
        )
        let kept = run.base.report.mutants.filter { mutant in
            run.states[MergeModel.normal(mutant.path)].map(MergeModel.keepsRows) ?? false
        }
        let expected = kept.map(identity).sorted()
        let actual = report.mutants.map(identity).sorted()
        #expect(
            actual == expected,
            "conservation: rows \(actual.map(PBTTrace.ascii)), kept \(expected.map(PBTTrace.ascii))"
        )
        let carried = report.mutants.allSatisfy(\.carried)
        #expect(carried, "conservation: a kept row isn't marked carried")
        return onceEach && actual == expected && carried
    }

    /// The biconditional: `report` is complete exactly when no path of
    /// `states` is unresolved (the run wrote no results file). It restates
    /// the merge's own expression, so it pins that expression as a
    /// regression, not as an independent oracle.
    static func checkComplete(_ states: [String: MergeModel.PathState], report: MutationReport) -> Bool {
        let expected = MergeModel.isComplete(states.values, results: nil)
        #expect(report.complete == expected, "biconditional: complete is \(report.complete), the model \(expected)")
        return report.complete == expected
    }

    /// Referential integrity, for a run that wrote no results file (so it
    /// adds no run): `report`'s runs are numbered `0..<runs.count`, each a
    /// copy of a run of `run`'s base renumbered and naming the base it came
    /// from (`MutationRunRecord.renumbered`), copied exactly when a kept row
    /// or a carried entry names it (the runs the mutants refer to,
    /// `MutationReport.runs`); each kept row and each entry with a run
    /// names, by its new number, the run its base row or entry named; and
    /// the suspect tests are the base's of the runs copied, renumbered with
    /// them (design v1 §5.1's ReferentialIntegrity).
    static func checkReferences(_ run: MergeBase.Run, report: MutationReport) -> Bool {
        let base = run.base.report
        let numbered = report.runs.map(\.ordinal) == Array(0..<report.runs.count)
        #expect(numbered, "references: runs numbered \(report.runs.map(\.ordinal))")
        var origin: [Int: Int] = [:]
        for copy in report.runs {
            let source = base.runs.first { $0.renumbered(copy.ordinal, carriedFrom: run.base.source) == copy }
            origin[copy.ordinal] = source?.ordinal
        }
        let copied = origin.count == report.runs.count && Set(origin.values).count == origin.count
        let ordinals = report.runs.map(\.ordinal)
        #expect(copied, "references: runs \(ordinals) aren't each a base run carried from the base")
        let carried = base.files.filter { file in
            run.states[MergeModel.normal(file.path)].flatMap(MergeModel.entry)?.disposition == .carried
        }
        let kept = base.mutants.filter { run.states[MergeModel.normal($0.path)].map(MergeModel.keepsRows) ?? false }
        let named = Set(kept.map(\.run) + carried.compactMap(\.run))
        let copiedRuns = Set(origin.values)
        #expect(copiedRuns == named, "references: runs copied \(copiedRuns.sorted()), named \(named.sorted())")
        let rows = Dictionary(base.mutants.map { (identity(of: $0), $0.run) }) { first, _ in first }
        let rowsNamed = report.mutants.allSatisfy { origin[$0.run] == rows[identity(of: $0)] }
        #expect(rowsNamed, "references: a kept row names another run than its base row's")
        let files = Dictionary(base.files.map { (MergeModel.normal($0.path), $0.run) }) { first, _ in first }
        let filesNamed = report.files.allSatisfy { file in
            file.run.map { origin[$0] == files[MergeModel.normal(file.path)] } ?? true
        }
        #expect(filesNamed, "references: an entry names another run than the base's entry")
        let renumber = Dictionary(origin.map { ($1, $0) }) { first, _ in first }
        let suspects = base.suspectTests.compactMap { test in
            renumber[test.run].map { run in
                MutationSuspectTest(
                    name: test.name,
                    file: test.file,
                    run: run,
                    why: test.why,
                    files: test.files,
                    filesWithKills: test.filesWithKills
                )
            }
        }
        let suspectsKept = Set(report.suspectTests) == Set(suspects) && report.suspectTests.count == suspects.count
        #expect(
            suspectsKept,
            "references: suspect tests \(report.suspectTests.count), the base's renumbered \(suspects.count)"
        )
        return numbered && copied && copiedRuns == named && rowsNamed && filesNamed && suspectsKept
    }

    /// Locality: `local`, the merge of `run` with its locality path edited
    /// again, gives every other path the disposition `merged` gives it, and
    /// the edited path the model's.
    static func checkLocality(_ run: MergeBase.Run, merged: MutationReport, local: MutationReport) -> Bool {
        let before = entries(of: merged.files)
        let after = entries(of: local.files)
        let moved = Set(before.keys).union(after.keys).filter { path in
            path != run.localPath && before[path]?.disposition != after[path]?.disposition
        }
        let edit = run.localPath.map(PBTTrace.ascii) ?? "nothing"
        #expect(moved.isEmpty, "locality: editing \(edit) moved \(moved.sorted().map(PBTTrace.ascii))")
        let edited = run.localPath.map { path in
            after[path]?.disposition == run.localStates[path].flatMap(MergeModel.entry)?.disposition
        } ?? true
        #expect(edited, "locality: the edited path's disposition isn't the model's")
        return moved.isEmpty && edited
    }

    /// Stated order: `reordered`, merged from the base with its rows and
    /// the selection reordered, is `merged`, report and notes, and the
    /// files are in NFC order.
    static func checkOrder(_ merged: MutationMerge.Merged, reordered: MutationMerge.Merged) -> Bool {
        let same = reordered.report == merged.report && reordered.notes == merged.notes
        #expect(same, "stated order: reordering the base's rows or the selection changed the merge")
        let paths = merged.report.files.map(\.path)
        let inOrder = zip(paths, paths.dropFirst()).allSatisfy { MergeModel.precedes($0, $1) }
        #expect(inOrder, "stated order: files not in NFC order: \(paths.map(PBTTrace.ascii))")
        return same && inOrder
    }
}
