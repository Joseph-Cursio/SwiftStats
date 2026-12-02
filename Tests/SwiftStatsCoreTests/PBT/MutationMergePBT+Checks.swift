//
//  MutationMergePBT+Checks.swift
//  SwiftStatsCoreTests
//
//  M1's postconditions (test design §5.2), each a check the property, its
//  examples and the planted-defect meta-tests share, over runs that wrote
//  a results file and runs that didn't: every path's entry is the model's,
//  its hash the new tree's or none for a deleted path (outcome); every path of the base's tree and the new tree has one
//  entry, and the rows are exactly the base rows of carried paths and of
//  paths in neither tree the run has no mutant in, marked carried, and the
//  run's fresh ones, each carried row the base's placed again on this
//  scan's records (conservation); the results are complete exactly when
//  the run's are (or it wrote none) and no path is unresolved (the
//  biconditional); the runs are the base's that a kept row or a carried
//  entry names, numbered from 0, naming the base, then the run's own,
//  naming none, and every row, entry and suspect test names its run by the
//  new number (referential integrity); the results are dated when the
//  newest run's first session started, the run's own when it wrote a
//  results file and the base's otherwise (time); one more edit changes
//  only the edited path's disposition (locality); and reordering the
//  base's rows and the selection changes nothing, the files in NFC order
//  (stated order). Each returns whether its law held and records an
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
        identity(of: mutant.key)
    }

    /// A key as conservation compares it, its path in NFC.
    static func identity(of key: MutantKey) -> String {
        "\(MergeModel.normal(key.path)):\(key.line):\(key.column)#\(key.occurrence) \(key.operatorID)"
    }

    /// Outcome: each path of `states` that has an entry has exactly the
    /// model's in `report` (hash, disposition, mark, and spelling by its
    /// bytes),
    /// and `report` has no entry the model lacks.
    static func checkOutcome(_ states: [String: MergeModel.PathState], report: MutationReport) -> Bool {
        let actual = entries(of: report.files)
        var held = true
        for (path, state) in states {
            let expected = MergeModel.entry(of: state)
            let file = actual[path]
            let entry = file.map { file in
                MergeModel.Entry(
                    spelling: file.path,
                    sha256: file.sha256,
                    disposition: file.disposition,
                    marked: file.changedTest
                )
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
    /// the paths the model keeps rows for (carried, or in neither tree with
    /// no mutant of the run),
    /// each marked carried, and one row for each of the run's fresh keys,
    /// not marked carried (so no base row of a retested, unlisted,
    /// unresolved or deleted path survives); and each carried row is its
    /// base row placed again on this scan's records, as the run's mapper
    /// places its key, file hash and mutated code, every field but the run
    /// it names (`namesRuns`) otherwise the base row's (`MutationMerge`'s
    /// header: "keeps the base's rows, carried, placed again on this scan's
    /// records").
    static func checkConservation(_ run: MergeBase.Run, report: MutationReport) -> Bool {
        let listed = run.base.report.files.filter { $0.disposition != .deleted && $0.sha256 != nil }.map(\.path)
        let swift = run.tree.keys.filter { $0.hasSuffix(MergeModel.swiftSuffix) }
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
        let expected = (kept.map { "carried \(identity(of: $0))" } + run.fresh.map { "fresh \(identity(of: $0))" })
            .sorted()
        let actual = report.mutants.map { "\($0.carried ? "carried" : "fresh") \(identity(of: $0))" }.sorted()
        #expect(
            actual == expected,
            "conservation: rows \(actual.map(PBTTrace.ascii)), kept and fresh \(expected.map(PBTTrace.ascii))"
        )
        let held = Dictionary(run.base.report.mutants.map { (identity(of: $0), $0) }) { first, _ in first }
        let misplaced = report.mutants.filter(\.carried).compactMap { row -> String? in
            held[identity(of: row)].flatMap { earlier in
                row == placedAgain(earlier, run: row.run, mapper: run.mapper) ? nil : identity(of: row)
            }
        }
        #expect(
            misplaced.isEmpty,
            "conservation: carried rows not their base rows placed again: \(misplaced.map(PBTTrace.ascii))"
        )
        return onceEach && actual == expected && misplaced.isEmpty
    }

    /// `mutant`, a base row, as a merge carries it: placed again by
    /// `mapper` on this scan's records (its anchor, place, owner and reason
    /// as `mapper` gives its key, file hash and mutated code), marked
    /// carried and naming run `run`, every other field the base row's.
    static func placedAgain(_ mutant: Mutant, run: Int, mapper: MutationMapper) -> Mutant {
        var anchorings: [String: MutantAnchoring] = [:]
        let placed = mapper.place(
            mutant.key,
            fileSHA256: mutant.fileSHA256,
            after: mutant.after,
            anchorings: &anchorings
        )
        return Mutant(
            path: mutant.path,
            line: mutant.line,
            column: mutant.column,
            occurrence: mutant.occurrence,
            operatorID: mutant.operatorID,
            anchor: placed.anchor,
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
            carried: true,
            reused: mutant.reused,
            rerun: mutant.rerun,
            place: placed.place,
            owner: placed.owner,
            reason: placed.reason
        )
    }

    /// The biconditional: `report` is complete exactly when the run's
    /// `results` are (or it wrote none, nil) and no path of `states` is
    /// unresolved. It restates the merge's own expression, so it pins that
    /// expression as a regression, not as an independent oracle.
    static func checkComplete(
        _ states: [String: MergeModel.PathState],
        results: MergeModel.RunResults?,
        report: MutationReport
    ) -> Bool {
        let expected = MergeModel.isComplete(states.values, results: results)
        #expect(report.complete == expected, "biconditional: complete is \(report.complete), the model \(expected)")
        return report.complete == expected
    }

    /// Referential integrity: `report`'s runs are numbered
    /// `0..<runs.count`: first copies of runs of `run`'s base, each
    /// renumbered and naming the base it came from
    /// (`MutationRunRecord.renumbered`), copied exactly when a kept row or
    /// a carried entry names it (the runs the mutants refer to,
    /// `MutationReport.runs`), then, when the run wrote a results file, its
    /// own record, numbered next and naming no base; and every row, entry
    /// and suspect test names its run by the new number (`namesRuns`)
    /// (design v1 §5.1's ReferentialIntegrity).
    static func checkReferences(_ run: MergeBase.Run, report: MutationReport) -> Bool {
        let base = run.base.report
        let numbered = report.runs.map(\.ordinal) == Array(0..<report.runs.count)
        #expect(numbered, "references: runs numbered \(report.runs.map(\.ordinal))")
        let copies = run.record == nil ? report.runs : Array(report.runs.dropLast())
        let ordinal = copies.count
        let own = run.record.map { report.runs.last == $0.renumbered(ordinal, carriedFrom: nil) } ?? true
        #expect(own, "references: the last run isn't the run's own, numbered \(ordinal) and naming no base")
        var origin: [Int: Int] = [:]
        for copy in copies {
            let source = base.runs.first { $0.renumbered(copy.ordinal, carriedFrom: run.base.source) == copy }
            origin[copy.ordinal] = source?.ordinal
        }
        let copied = origin.count == copies.count && Set(origin.values).count == origin.count
        #expect(copied, "references: runs \(copies.map(\.ordinal)) aren't each a base run carried from the base")
        let carried = base.files.filter { file in
            run.states[MergeModel.normal(file.path)].flatMap(MergeModel.entry)?.disposition == .carried
        }
        let kept = base.mutants.filter { run.states[MergeModel.normal($0.path)].map(MergeModel.keepsRows) ?? false }
        let named = Set(kept.map(\.run) + carried.compactMap(\.run))
        let copiedRuns = Set(origin.values)
        #expect(copiedRuns == named, "references: runs copied \(copiedRuns.sorted()), named \(named.sorted())")
        let renumbered = namesRuns(run, report: report, origin: origin, ordinal: ordinal)
        return numbered && own && copied && copiedRuns == named && renumbered
    }

    /// Whether every row, entry and suspect test of `report` names its run
    /// by the new number, `origin` mapping each copied run's new number to
    /// its base number and `ordinal` being the run's own: a kept row and a
    /// carried entry name the copy of the run their base row or entry
    /// named, a fresh row and a retested entry the run's own, and any other
    /// entry none (the run that tested it, `MutationFile.run`); the
    /// suspect tests are the base's of the runs copied, renumbered with
    /// them, then those of the report that judged the run's kills, numbered
    /// as the run is.
    static func namesRuns(
        _ run: MergeBase.Run,
        report: MutationReport,
        origin: [Int: Int],
        ordinal: Int
    ) -> Bool {
        let base = run.base.report
        let isOwn = { (number: Int) in run.record != nil && number == ordinal }
        let rows = Dictionary(base.mutants.map { (identity(of: $0), $0.run) }) { first, _ in first }
        let rowsNamed = report.mutants.allSatisfy { mutant in
            mutant.carried ? origin[mutant.run] == rows[identity(of: mutant)] : isOwn(mutant.run)
        }
        #expect(rowsNamed, "references: a row names another run than its base row's, or a fresh one not the run's")
        let files = Dictionary(base.files.map { (MergeModel.normal($0.path), $0.run) }) { first, _ in first }
        let filesNamed = report.files.allSatisfy { file in
            switch file.disposition {
            case .tested:
                file.run.map(isOwn) ?? false

            case .carried:
                file.run.map { origin[$0] == files[MergeModel.normal(file.path)] } ?? false

            case .deleted, .unlisted, .unresolved, .untested:
                file.run == nil
            }
        }
        #expect(filesNamed, "references: an entry names another run than the one that tested it (`MutationFile.run`)")
        let renumber = Dictionary(origin.map { ($1, $0) }) { first, _ in first }
        let carried = base.suspectTests.compactMap { test in
            renumber[test.run].map { number in
                MutationSuspectTest(
                    name: test.name,
                    file: test.file,
                    run: number,
                    why: test.why,
                    files: test.files,
                    filesWithKills: test.filesWithKills
                )
            }
        }
        let own = run.record == nil ? [] : run.suspects.suspectTests.map { test in
            MutationSuspectTest(
                name: test.name,
                file: test.file,
                run: ordinal,
                why: test.reason,
                files: test.files,
                filesWithKills: test.filesWithKills
            )
        }
        let suspects = carried + own
        let suspectsKept = Set(report.suspectTests) == Set(suspects) && report.suspectTests.count == suspects.count
        let (count, expected) = (report.suspectTests.count, suspects.count)
        #expect(suspectsKept, "references: suspect tests \(count), the base's renumbered and the run's \(expected)")
        return rowsNamed && filesNamed && suspectsKept
    }

    /// Time: `report` is dated when the newest run's first session started
    /// (`MutationReport.collectedAt`): the start of `run`'s own record
    /// (`MutationRunRecord.startedAt`) when it wrote a results file, its
    /// run being the newest, and the base's date otherwise, its runs all
    /// being the base's.
    static func checkTime(_ run: MergeBase.Run, report: MutationReport) -> Bool {
        let expected = run.record?.startedAt ?? run.base.report.collectedAt
        let newest = run.record == nil ? "the base's date" : "the run's start"
        #expect(report.collectedAt == expected, "time: dated \(report.collectedAt), \(newest) \(expected)")
        return report.collectedAt == expected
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
