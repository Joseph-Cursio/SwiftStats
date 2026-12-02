//
//  MergeBase+Results.swift
//  SwiftStatsCoreTests
//
//  The results file of an M1 case whose run wrote one (test design §5.2,
//  step 25b), written through `ResultsLines` and read through
//  `MutationResultsFile.read` (v1 §5.1's `retest`), as a `--since` run
//  leaves it: one session whose header holds the new tree, the run's
//  choice (`since.files`, each chosen path with its hash) and the keys
//  retested as not covered; a killed mutant line for each key retested by
//  a line, with its file's hash; and an `end` line, finished. Complete
//  results discover exactly the lines' mutants, incomplete ones one more.
//  A fresh result names one of the path's keys: its first base row's, as
//  the recorded run holds it, or, for a path the base holds no row of, a
//  key on its first line. The run's record is the one the merge gets, and
//  a report naming one suspect test judged its kills, so the merge has
//  the new run's suspect tests to number.
//

import Foundation
@testable import SwiftStatsCore

extension MergeBase {
    /// What a case's run that wrote a results file left.
    struct Written: Sendable {
        /// Its results file, read.
        let results: MutationResults
        /// The same file with the locality path edited in its tree.
        let localResults: MutationResults
        /// The run's record.
        let record: MutationRunRecord
        /// The report that judged its kills.
        let suspects: SuspectReport
        /// The keys of its mutants, tested or not covered, as written.
        let fresh: [MutantKey]
        /// What the model knows of it.
        let model: MergeModel.RunResults
    }

    /// The commit the run tested.
    static let runCommit = "c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2"
    /// The operator of the key on a path the base holds no row of.
    static let freshOperator = "RelationalBoundary"
    /// The report that judged the run's kills: suspects checked, one
    /// suspect test, no kill flagged.
    static let suspects = SuspectReport(
        flagged: [],
        reported: [],
        suspectsChecked: true,
        suspectTests: [
            SuspectReport.SuspectTest(
                name: "flaky()",
                file: "SignTests.swift",
                reason: .controlRun,
                files: nil,
                filesWithKills: nil
            )
        ],
        unreadableKeys: 0,
        read: true
    )

    /// Where the store keeps the results file of a run at `commit`.
    static func resultsFile(at commit: String) -> String {
        ".swiftstats/mutation/runs/\(commit)/results.jsonl"
    }

    /// The lines of a results file over `tree` with a mutant line for each
    /// of `tested`, `uncovered` listed as not covered, `chosen` chosen,
    /// and `complete` or one mutant short of it.
    static func lines(
        tree: [String: String],
        tested: [MutantKey],
        uncovered: [MutantKey],
        chosen: [String],
        complete: Bool
    ) -> [String] {
        let since = ResultsLines.Since(files: Dictionary(chosen.map { ($0, tree[$0] ?? "") }) { first, _ in first })
        let header = ResultsLines.Header(
            discovered: tested.count + (complete ? 0 : 1),
            tree: tree,
            notCovered: uncovered,
            since: since
        )
        let mutants = tested.map { key in
            ResultsLines.mutant(ResultsLines.Mutant(
                path: key.path,
                line: key.line,
                column: key.column,
                occurrence: key.occurrence,
                operatorID: key.operatorID,
                fileSHA256: tree[key.path]
            ))
        }
        return [ResultsLines.header(header)] + mutants + [ResultsLines.end(ResultsLines.End())]
    }

    /// The key `slot`'s fresh result names, spelled `spelling`: its first
    /// base row's, or one on its first line when the base holds no row of
    /// it.
    func freshKey(of slot: MergeSlot, spelled spelling: String) -> MutantKey {
        guard let row = rows(of: slot).first else {
            return MutantKey(path: spelling, operatorID: Self.freshOperator, line: 1, column: 1, occurrence: 0)
        }
        return MutantKey(
            path: spelling,
            operatorID: row.operatorID,
            line: row.line,
            column: row.column,
            occurrence: row.occurrence
        )
    }

    /// `results`, `input`'s run's, written over `tree` and, for the
    /// locality check, over `localTree`, each path spelled as the results
    /// spell it after `input`'s tree command, and read: a run at
    /// `runCommit` whose kills `suspects` judged.
    func written(
        _ results: MergeCase.Results,
        of input: MergeCase,
        tree: [String: String],
        localTree: [String: String]
    ) throws -> Written {
        let spellings = MergeSlot.allCases.map { slot in (slot, slot.resultSpelling(after: input.tree[slot])) }
        return try written(
            results,
            spelled: Dictionary(uniqueKeysWithValues: spellings),
            tree: tree,
            localTree: localTree,
            run: (Self.runCommit, Self.suspects)
        )
    }

    /// `results` written over `tree` and, for the locality check, over
    /// `localTree`, each path spelled as `spellings` says, and read: the
    /// results of a run at `run.commit` whose kills `run.suspects` judged.
    func written(
        _ results: MergeCase.Results,
        spelled spellings: [MergeSlot: String],
        tree: [String: String],
        localTree: [String: String],
        run: (commit: String, suspects: SuspectReport)
    ) throws -> Written {
        var tested: [MutantKey] = []
        var uncovered: [MutantKey] = []
        var chosen: [String] = []
        for slot in MergeSlot.allCases {
            let spelling = spellings[slot] ?? slot.path
            switch results.commands[slot] {
            case nil:
                break

            case .choose:
                chosen.append(spelling)

            case .retest:
                tested.append(freshKey(of: slot, spelled: spelling))

            case .retestUncovered:
                uncovered.append(freshKey(of: slot, spelled: spelling))
            }
        }
        let complete = results.complete
        let drawn = try ResultsLines.results(
            Self.lines(tree: tree, tested: tested, uncovered: uncovered, chosen: chosen, complete: complete)
        )
        let local = try ResultsLines.results(
            Self.lines(tree: localTree, tested: tested, uncovered: uncovered, chosen: chosen, complete: complete)
        )
        let fresh = tested + uncovered
        return Written(
            results: drawn,
            localResults: local,
            record: MutationMapper.run(
                drawn,
                ordinal: 0,
                resultsFile: Self.resultsFile(at: run.commit),
                git: SnapshotHarness.git(commit: run.commit),
                suspects: run.suspects
            ),
            suspects: run.suspects,
            fresh: fresh,
            model: MergeModel.RunResults(chosen: chosen, fresh: fresh.map(\.path), complete: complete, tree: tree)
        )
    }
}
