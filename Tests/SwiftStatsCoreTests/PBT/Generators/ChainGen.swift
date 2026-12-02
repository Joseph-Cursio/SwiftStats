//
//  ChainGen.swift
//  SwiftStatsCoreTests
//
//  What M1's chains draw (test design §5.2, step 25c, D14): two or three
//  `--since` runs, each of at most six commands, each command a path and
//  what happens to it (a tree command, a base command in the first run
//  only, a selection, or a results file command), read against the trees
//  the earlier runs left (`MergeChain`), so every precondition holds
//  whatever else is drawn; whether each run wrote a results file, complete
//  or not; whether it covers each production path it changes, as a
//  `--since` run does (its selection holds the path, or its results retest
//  it), and whether it sweeps, covering every production path the
//  previous run didn't retest, so the runs the base holds are dropped and
//  renumbered; the locality pick; and the keys reordering the base's rows
//  and the selection. Each decision shrinks toward fewer runs, fewer
//  commands, no results file and no reordering. And the classes a chain
//  falls in, which `MergeChainGenTests` counts exactly and the property
//  tallies, once per chain: a second and a third run merged onto merged
//  bases, a base holding several runs, a base run dropped or renumbered, a
//  copied run copied again, a base suspect test dropped or renumbered, a
//  base listing deleted paths, holding rows of a path it has no entry for,
//  or holding unlisted paths, each outcome in a later run, and a run merged
//  again onto its own merge, with a results file and without one.
//

import PropertyBased
@testable import SwiftStatsCore

/// What M1's chains draw, and the classes of a drawn chain.
enum ChainGen {
    /// One command's raw decisions.
    struct Step: Sendable {
        /// Its path, modulo the paths' count.
        let slot: Int
        /// What kind of command it is: below `heldKind` a tree command, at
        /// it a base command (a tree command after the first run), below
        /// `resultKind` a selection, else a results file command.
        let kind: Int
        /// Which of the path's commands of that kind, modulo their count.
        let variant: Int
        /// Whether the run covers the production path a tree command
        /// changes: from `coverNone` on.
        let cover: Int
        /// Which of the path's results file commands covers it, modulo
        /// their count: a decision of its own, so the covering command is
        /// independent of the tree command.
        let coverVariant: Int
    }

    /// One run's raw decisions.
    struct Link: Sendable {
        /// Its commands, in order.
        let steps: [Step]
        /// Its results file: below `resultsNone` (`firstResultsNone` for
        /// the first run) none, below `resultsIncomplete` complete, else
        /// incomplete.
        let results: Int
        /// Whether it sweeps, a later run only: from `sweepNone` on.
        let sweep: Int
        /// The raw pick of the locality path.
        let local: Int
        /// The keys ordering the base's rows.
        let rowKeys: [Int]
        /// The keys ordering the selection.
        let selectionKeys: [Int]
    }

    /// A run's tree and base commands, and the production paths whose
    /// change it covers, with the variant each covering command takes.
    struct TreeSteps: Sendable {
        /// Its tree commands.
        var tree: [MergeSlot: MergeSlot.TreeCommand] = [:]
        /// Its base commands (the first run only).
        var held: [MergeSlot: MergeSlot.HeldCommand] = [:]
        /// The production paths a tree command changes that it covers.
        var covered: [MergeSlot: Int] = [:]
    }

    /// The fewest runs in a chain: design §5.2.
    static let fewestRuns = 2
    /// The values the chain's length decision takes: at 0 two runs, above
    /// it three (design §5.2's most). Assumed: three runs in two chains of
    /// three, so the third run's antecedents fire often.
    static let lengthChoices = 3
    /// The index of a chain's third run, counting from 0.
    static let thirdRunIndex = fewestRuns
    /// The most commands a run holds: design §5.2.
    static let mostSteps = 6
    /// The values a command's kind takes.
    static let kindChoices = 16
    /// The kind of a base command: kinds below it are tree commands, eight
    /// in sixteen. Assumed: about one and a half tree commands a run.
    static let heldKind = 8
    /// The first kind of a results file command: kinds between `heldKind`
    /// and it are selections, two in sixteen, and from it on results file
    /// commands, five in sixteen. Assumed: a later run renumbers a base run
    /// only when the run before it retested a path, so results file
    /// commands are not rare.
    static let resultKind = 11
    /// The values a command's variant, and its cover variant, take.
    /// Forced: 12 is the least common multiple of every path's count of
    /// commands of a kind (1 to 4), so each command is equally likely.
    static let variantChoices = 12
    /// The values a command's cover decision takes.
    static let coverChoices = 8
    /// The cover decisions meaning the run leaves the change uncovered: one
    /// in eight. Assumed: an uncovered change of a production path leaves
    /// it unresolved, and an incomplete merge ends the chain (the product
    /// refuses an incomplete base, `MutationBase.select`), so most changes
    /// are covered and most chains reach their last run.
    static let coverNone = 1
    /// The values a run's results decision takes.
    static let resultsChoices = 16
    /// The results decisions meaning a later run wrote no results file:
    /// eight in sixteen.
    static let resultsNone = 8
    /// The results decisions meaning the first run wrote no results file:
    /// three in sixteen. Assumed: a later run renumbers a base run only
    /// after a run that retested a path, and the first run's results are
    /// what most later runs build on.
    static let firstResultsNone = 3
    /// The first results decision meaning an incomplete results file: one
    /// in sixteen, the decisions from `resultsNone` (or
    /// `firstResultsNone`) up to it complete.
    /// Assumed, as for `coverNone`.
    static let resultsIncomplete = 15
    /// The values a later run's sweep decision takes.
    static let sweepChoices = 4
    /// The sweep decisions meaning a later run doesn't sweep: one in four
    /// (the first run never does). Assumed: a sweep after a run that wrote
    /// results drops the runs before it and keeps that run's, which a base
    /// run renumbered needs; a sweep in the first run would leave the
    /// second run's base one run only.
    static let sweepNone = 1

    /// What a chain counts when its second run merges onto a merged base.
    static let secondRun = "second run merged"
    /// What it counts when its third run does.
    static let thirdRun = "third run merged"
    /// What it counts when a later run's base holds several runs.
    static let severalRuns = "base holds several runs"
    /// What it counts when a later run drops a base run.
    static let runDropped = "base run dropped"
    /// What it counts when a later run copies a base run under another
    /// number.
    static let runRenumbered = "base run renumbered"
    /// What it counts when a later run copies a run the base copied.
    static let copiedAgain = "copied run copied again"
    /// What it counts when a later run drops a base suspect test.
    static let suspectDropped = "base suspect test dropped"
    /// What it counts when a later run keeps a base suspect test under
    /// another run number.
    static let suspectRenumbered = "base suspect test renumbered"
    /// What it counts when a later run's base lists a deleted path.
    static let baseDeleted = "base lists a deleted path"
    /// What it counts when a later run's base holds rows of a path it has
    /// no entry for.
    static let baseRowsOnly = "base holds rows only"
    /// What it counts when a later run's base holds an unlisted path.
    static let baseUnlisted = "base holds an unlisted path"
    /// What it counts when a complete merge of a run that wrote a results
    /// file is merged again.
    static let againWith = "merged again, with results file"
    /// What it counts when one of a run that wrote none is.
    static let againWithout = "merged again, no results file"

    /// The classes the property requires to have fired: every class but a
    /// base holding rows only and a later run's unresolved path, which
    /// fire in about one chain in nine and one in thirty (a path held as
    /// rows only is a first-run command, and an unresolved path ends the
    /// chain), and which `MergeChainGenTests` counts.
    static let required = [secondRun, thirdRun, severalRuns, runDropped, runRenumbered, copiedAgain]
        + [suspectDropped, suspectRenumbered, baseDeleted, baseUnlisted, againWith, againWithout]
        + [MergeModel.Outcome.carried, .deleted, .retested, .unlisted, .untested].map(later)

    /// One run's commands.
    static let steps = zip(
        Gen<Int>.value(in: 0...(MergeSlot.allCases.count - 1)),
        Gen<Int>.value(in: 0...(kindChoices - 1)),
        Gen<Int>.value(in: 0...(variantChoices - 1)),
        Gen<Int>.value(in: 0...(coverChoices - 1)),
        Gen<Int>.value(in: 0...(variantChoices - 1))
    )
    .map { slot, kind, variant, cover, coverVariant in
        Step(slot: slot, kind: kind, variant: variant, cover: cover, coverVariant: coverVariant)
    }
    .array(of: 0...mostSteps)

    /// One run's decisions.
    static let links = zip(
        steps,
        Gen<Int>.value(in: 0...(resultsChoices - 1)),
        Gen<Int>.value(in: 0...(sweepChoices - 1)),
        Gen<Int>.value(in: 0...MergeGen.largestPick),
        Gen<Int>.value(in: 0...(MergeGen.rowKeyCount - 1)).array(of: MergeGen.rowKeyCount),
        Gen<Int>.value(in: 0...(MergeSlot.allCases.count - 1)).array(of: MergeSlot.allCases.count)
    )
    .map { steps, results, sweep, local, rowKeys, selectionKeys in
        Link(steps: steps, results: results, sweep: sweep, local: local, rowKeys: rowKeys, selectionKeys: selectionKeys)
    }

    /// The chains M1 draws.
    static let chains = zip(links.array(of: fewestRuns + 1), Gen<Int>.value(in: 0...(lengthChoices - 1)))
        .map { links, length in chain(links, runs: length == 0 ? fewestRuns : fewestRuns + 1) }

    /// The chain of the first `runs` of `links`, each run's commands read
    /// against the tree the runs before it left.
    static func chain(_ links: [Link], runs: Int) -> MergeChain {
        var spellings = MergeChain.initial
        var retested: Set<MergeSlot> = []
        var cases: [MergeCase] = []
        for (index, link) in links.prefix(runs).enumerated() {
            let drawn = mergeCase(link, first: index == 0, spellings: spellings, retestedBefore: retested)
            cases.append(drawn)
            spellings = MergeChain.spellings(after: drawn.tree, from: spellings)
            retested = Set((drawn.results?.commands.keys).map(Array.init) ?? []).filter(\.isProduction)
        }
        return MergeChain(links: cases)
    }

    /// The tree and base commands `link`'s steps make of a run, the first
    /// of its chain or not (`first`), whose previous tree spells paths as
    /// `spellings` says: the first step on a path of each kind counts, and
    /// a covered step changing a production path (an add, an edit, a
    /// case-only rename) is covered, by the command its cover variant
    /// picks.
    static func treeSteps(_ link: Link, first: Bool, spellings: [MergeSlot: MergeChain.Spelling]) -> TreeSteps {
        let slots = MergeSlot.allCases
        var drawn = TreeSteps()
        for step in link.steps where step.kind <= heldKind {
            let slot = slots[step.slot % slots.count]
            if first, step.kind == heldKind {
                drawn.held[slot] = drawn.held[slot] ?? MergeGen.pick(step.variant, none: 0, among: slot.heldCommands)
                continue
            }
            let commands = first ? slot.treeCommands : MergeChain.laterTreeCommands(of: slot, spelled: spellings[slot])
            guard drawn.tree[slot] == nil, let command = MergeGen.pick(step.variant, none: 0, among: commands) else {
                continue
            }
            drawn.tree[slot] = command
            if step.cover >= coverNone, slot.isProduction, [.add, .edit, .caseRename].contains(command) {
                drawn.covered[slot] = step.coverVariant
            }
        }
        return drawn
    }

    /// The case `link` makes of a run, the first of its chain or not
    /// (`first`), whose previous tree spells paths as `spellings` says, and
    /// whose previous run retested the production paths `retestedBefore`:
    /// its tree and base commands (`treeSteps`), its selection and results
    /// file commands read after its tree commands, then each covered path
    /// and, when it sweeps, each production path of its new tree the
    /// previous run didn't retest, selected when it wrote no results file
    /// and retested otherwise (unless a command records it already).
    static func mergeCase(
        _ link: Link,
        first: Bool,
        spellings: [MergeSlot: MergeChain.Spelling],
        retestedBefore: Set<MergeSlot>
    ) -> MergeCase {
        let slots = MergeSlot.allCases
        let drawn = treeSteps(link, first: first, spellings: spellings)
        let tree = drawn.tree
        let covered = drawn.covered
        let after = MergeChain.spellings(after: tree, from: spellings)
        let wroteResults = link.results >= (first ? firstResultsNone : resultsNone)
        var selected: Set<MergeSlot> = []
        var recorded: [MergeSlot: MergeSlot.ResultCommand] = [:]
        for step in link.steps where step.kind > heldKind {
            let slot = slots[step.slot % slots.count]
            if step.kind < resultKind {
                selected.insert(slot)
            } else if wroteResults, recorded[slot] == nil {
                let commands = MergeChain.resultCommands(of: slot, spelled: after[slot])
                recorded[slot] = MergeGen.pick(step.variant, none: 0, among: commands)
            }
        }
        let swept = first == false && link.sweep >= sweepNone
            ? slots.filter { $0.isProduction && after[$0] != nil && retestedBefore.contains($0) == false }
            : []
        let covering = slots.compactMap { slot in covered[slot].map { (slot, $0) } } + swept.map { ($0, 0) }
        for (slot, variant) in covering {
            if wroteResults {
                let commands = MergeChain.resultCommands(of: slot, spelled: after[slot])
                recorded[slot] = recorded[slot] ?? MergeGen.pick(variant, none: 0, among: commands)
            } else {
                selected.insert(slot)
            }
        }
        return MergeCase(
            tree: tree,
            held: drawn.held,
            selected: selected,
            results: wroteResults
                ? MergeCase.Results(complete: link.results < resultsIncomplete, commands: recorded)
                : nil,
            local: link.local,
            rowKeys: link.rowKeys,
            selectionKeys: link.selectionKeys
        )
    }
}
