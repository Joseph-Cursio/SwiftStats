//
//  MergeBase+Chain.swift
//  SwiftStatsCoreTests
//
//  A later run of an M1 chain applied (test design §5.2, step 25c): its
//  base is the previous run's merged report, a snapshot at the commit that
//  run tested, as consecutive `--since` runs merge; its new tree is the
//  previous run's new tree with its tree commands applied (an added path
//  spelled as the fixture spells it, an edit giving the path this run's
//  hash, a case-only rename and a respelling keeping the bytes); its
//  selection and results file spell each path as `MergeBase+Results`
//  does (`Café.swift` precomposed, any other path as the new tree spells
//  it); and its run, when it wrote a results file, tests its own commit
//  and names its own suspect test, so each run of a chain can be told
//  from the others once the merges copy and renumber them.
//

import Foundation
@testable import SwiftStatsCore

extension MergeBase {
    /// The hex digit of the hash an edit gives a path in each later run,
    /// in run order (the first run's is `editedHash`'s). Assumed: a chain
    /// holds at most three runs (`ChainGen`); a longer one reuses them.
    static let laterEdits = ["1", "2"]
    /// The hex digit of the hash a path added in each later run has, in
    /// run order (the first run's is `addedHash`'s), as assumed for
    /// `laterEdits`.
    static let laterAdds = ["3", "4"]
    /// The commit each later run tests, in run order (the first run's is
    /// `runCommit`), as assumed for `laterEdits`.
    static let laterCommits = [
        "c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3",
        "c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4c4"
    ]

    /// The commit run `index` of a chain (from 0) tests: `runCommit` for
    /// the first, as `applying(_:)` writes its results, then
    /// `laterCommits`.
    static func commit(ofRun index: Int) -> String {
        index > 0 ? laterCommits[(index - 1) % laterCommits.count] : runCommit
    }

    /// The report that judged the kills of run `index` of a chain (from
    /// 0): `suspects` for the first, and for a later one the same naming
    /// its own suspect test.
    static func suspects(ofRun index: Int) -> SuspectReport {
        guard index > 0 else {
            return suspects
        }
        return SuspectReport(
            flagged: [],
            reported: [],
            suspectsChecked: true,
            suspectTests: [
                SuspectReport.SuspectTest(
                    name: "flaky\(index + 1)()",
                    file: "SignTests.swift",
                    reason: .controlRun,
                    files: nil,
                    filesWithKills: nil
                )
            ],
            unreadableKeys: 0,
            read: true
        )
    }

    /// The hash `slot`'s path has in the new tree of later run `index`
    /// (from 1) after `command`, an edit or an add.
    static func hash(after command: MergeSlot.TreeCommand, inRun index: Int) -> String {
        let digits = command == .add ? laterAdds : laterEdits
        return String(repeating: digits[(index - 1) % digits.count], count: hashLength)
    }

    /// The key by which `tree` spells `slot`'s path, in any spelling the
    /// commands give it; nil when it lacks the path.
    static func spelling(of slot: MergeSlot, in tree: [String: String]) -> String? {
        tree.keys.first { key in key == slot.path || key == slot.caseRenamed }
    }

    /// `command` applied in later run `index` (from 1) to `slot`, which
    /// `tree` spells `spelling` (nil when it lacks it); returns how the
    /// tree spells the path afterwards (nil when it lacks it).
    private static func applied(
        _ command: MergeSlot.TreeCommand?,
        to slot: MergeSlot,
        spelled spelling: String?,
        in tree: inout [String: String],
        run index: Int
    ) -> String? {
        guard let command, let held = spelling ?? (command == .add ? slot.path : nil) else {
            return spelling
        }
        let hash = tree[held]
        tree[held] = nil
        switch command {
        case .add, .edit:
            tree[held] = Self.hash(after: command, inRun: index)
            return held

        case .caseRename:
            tree[slot.caseRenamed] = hash
            return slot.caseRenamed

        case .delete, .rowsOnly:
            return nil

        case .respell:
            tree[MergeSlot.precomposedCafe] = hash
            return MergeSlot.precomposedCafe
        }
    }

    /// `input`, run `index` of a chain (from 1), applied after `previous`,
    /// whose merge left `merged`: the base is `merged`, a snapshot at the
    /// commit run `index - 1` tested, the new tree `previous`' with
    /// `input`'s tree commands applied, and the run, when it wrote a
    /// results file, one at `commit(ofRun: index)`; throws when its results
    /// file doesn't read.
    func applying(_ input: MergeCase, run index: Int, after previous: Run, merged: MutationReport) throws -> Run {
        var tree = previous.tree
        var spellings: [MergeSlot: String] = [:]
        var selection: [String] = []
        for slot in MergeSlot.allCases {
            let before = Self.spelling(of: slot, in: previous.tree)
            let after = Self.applied(input.tree[slot], to: slot, spelled: before, in: &tree, run: index)
            let spelled = slot == .cafe ? MergeSlot.precomposedCafe : after ?? before ?? slot.path
            spellings[slot] = spelled
            if input.selected.contains(slot) {
                selection.append(spelled)
            }
        }
        let run = (commit: Self.commit(ofRun: index), suspects: Self.suspects(ofRun: index))
        return try assembled(
            Self.base(merged, at: Self.commit(ofRun: index - 1)),
            input: input,
            tree: tree,
            selection: selection
        ) { results, tree, localTree in
            try self.written(results, spelled: spellings, tree: tree, localTree: localTree, run: run)
        }
    }
}
