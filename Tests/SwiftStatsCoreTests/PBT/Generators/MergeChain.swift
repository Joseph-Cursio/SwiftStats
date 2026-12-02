//
//  MergeChain.swift
//  SwiftStatsCoreTests
//
//  One drawn chain of M1 `--since` runs (test design §5.2, step 25c): two
//  or three runs, each an M1 case (`MergeCase`) whose base is the previous
//  run's merged report, as consecutive `--since` runs merge, the first's
//  base being the fixture's recorded run. Only the first run's case holds
//  base commands (what the base holds of a path is the previous merge's
//  report after that), and each later run's tree commands act on the
//  previous run's new tree: a path the previous tree lacks can only be
//  added; one it holds can be edited or deleted, renamed in case while its
//  name is still as the fixture spells it, and respelled while it is
//  decomposed. Which paths a tree holds, and how it spells each, follows
//  from the commands alone (`spellings(after:)`).
//

import Testing

/// One drawn chain of `--since` runs.
struct MergeChain: Sendable, CustomTestStringConvertible {
    /// How a tree spells a path it holds.
    enum Spelling: Sendable {
        /// Its file name in lower case, after a case-only rename.
        case lowerCase
        /// As the fixture, or `add`, spells it.
        case original
        /// `Café.swift` precomposed, after a respelling.
        case precomposed
    }

    /// How the base's tree spells each path it holds, before the first
    /// run.
    static let initial = Dictionary(
        uniqueKeysWithValues: MergeSlot.allCases.filter(\.isHeld).map { ($0, Spelling.original) }
    )

    /// The runs, in order, each merged onto the previous one's report.
    let links: [MergeCase]

    /// Each run's case, numbered from 1.
    var testDescription: String {
        links.enumerated()
            .map { index, link in "run \(index + 1): \(link.testDescription)" }
            .joined(separator: " | ")
    }

    /// How the trees spell each path, by slot, before each run: the base's
    /// tree before the first, then each run's new tree.
    var spellings: [[MergeSlot: Spelling]] {
        links.reduce(into: [Self.initial]) { trees, link in
            trees.append(Self.spellings(after: link.tree, from: trees.last ?? Self.initial))
        }
    }

    /// How a tree spelling paths as `before` does spells them after the
    /// tree commands `commands`: added paths as the fixture spells them,
    /// deleted ones (and those held as rows only) gone, a case-only rename
    /// in lower case, a respelling precomposed, the rest as they were.
    static func spellings(
        after commands: [MergeSlot: MergeSlot.TreeCommand],
        from before: [MergeSlot: Spelling]
    ) -> [MergeSlot: Spelling] {
        var after = before
        for (slot, command) in commands {
            switch command {
            case .add:
                after[slot] = .original

            case .caseRename:
                after[slot] = .lowerCase

            case .delete, .rowsOnly:
                after[slot] = nil

            case .edit:
                break

            case .respell:
                after[slot] = .precomposed
            }
        }
        return after
    }

    /// The tree commands whose preconditions `slot` meets in a later run,
    /// the previous tree spelling it `spelling` (nil when it lacks it): add
    /// when it lacks it; else edit and delete, a case-only rename while
    /// it is spelled as the fixture spells it and its commands allow one,
    /// and a respelling while it is decomposed.
    static func laterTreeCommands(of slot: MergeSlot, spelled spelling: Spelling?) -> [MergeSlot.TreeCommand] {
        guard let spelling else {
            return [.add]
        }
        let renames: [MergeSlot.TreeCommand] = spelling == .original
            ? slot.treeCommands.filter { $0 == .caseRename || $0 == .respell }
            : []
        return [.edit, .delete] + renames
    }

    /// The results file commands whose preconditions `slot` meets when the
    /// new tree spells it `spelling` (nil when it lacks it): none when the
    /// tree lacks it or it isn't Swift; a production path can be retested
    /// by a mutant line or a not-covered mutant, or chosen alone; any other
    /// Swift path can only be chosen (`MergeSlot.resultCommands(after:)`'s
    /// assumed bound).
    static func resultCommands(of slot: MergeSlot, spelled spelling: Spelling?) -> [MergeSlot.ResultCommand] {
        guard spelling != nil, slot.path.hasSuffix(MergeModel.swiftSuffix) else {
            return []
        }
        return slot.isProduction ? [.retest, .retestUncovered, .choose] : [.choose]
    }

    /// The path of `slot` spelled `spelling`.
    static func path(of slot: MergeSlot, spelled spelling: Spelling) -> String {
        switch spelling {
        case .lowerCase:
            slot.caseRenamed

        case .original:
            slot.path

        case .precomposed:
            MergeSlot.precomposedCafe
        }
    }
}
