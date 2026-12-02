//
//  MergeGen.swift
//  SwiftStatsCoreTests
//
//  What M1 draws (test design §5.2, D14): for each path, at most one
//  command of the new tree and one of the base among those whose
//  preconditions it meets (`MergeSlot`), and whether SwiftMutator's
//  selection holds it; the locality check's pick; and the keys reordering
//  the base's rows and the selection. Each decision shrinks toward no
//  command, no selection and no reordering. And the classes a case falls
//  in, which `MergeGenTests` counts exactly and the property tallies: each
//  outcome a run without results can reach, the rows kept for a path in
//  neither tree, a reclassed path (and an unchanged one moved into
//  production or out of it), complete and incomplete results, and rarer
//  shapes the meta-test counts too (a respelling, a case-only rename, a
//  path the base lists deleted added again, a marked test path).
//

import PropertyBased

/// What M1 draws, and the classes of a drawn case.
enum MergeGen {
    /// One path's raw decisions.
    struct Decision: Sendable {
        /// Its tree command, read by `pick(_:none:among:)`.
        let tree: Int
        /// Its base command, read the same way.
        let held: Int
        /// Whether the selection holds it: its last value does.
        let select: Int
    }

    /// The values a path's tree decision takes. Forced: 12 is the least
    /// common multiple of every path's count of tree commands (1 to 4), so
    /// each command is equally likely.
    static let treeChoices = 48
    /// The tree decisions meaning no command: three in four. Assumed:
    /// about five tree commands a case (of nineteen paths) leave about one
    /// case in six complete, the rarest class the property requires.
    static let treeNone = 36
    /// The values a path's base decision takes, every path's count of base
    /// commands (0, 1 or 3) dividing the 6 that mean one.
    static let heldChoices = 30
    /// The base decisions meaning no command: four in five (assumed, as
    /// for the tree's).
    static let heldNone = 24
    /// The values a path's selection decision takes: one in four selects
    /// (assumed, as for the tree's).
    static let selectChoices = 4
    /// How many keys reorder the base's rows. Forced: at least the base's
    /// rows, two per production file, one for `Café.swift` and one for each
    /// of the five paths that aren't production a reclass can give a row.
    static let rowKeyCount = 20
    /// The largest raw pick of the locality path. Forced: a pick is read
    /// modulo at most 20 paths, and 65,536 values keep that within about
    /// one part in three thousand of uniform.
    static let largestPick = 65_535

    /// What a case counts when a path in neither tree keeps its rows.
    static let rowsOnly = "rows only"
    /// What it counts when a path is reclassed.
    static let reclassed = "reclass"
    /// What it counts when an unchanged path is production now and the
    /// base held it untested (the guard's antecedent: an edited one is
    /// unresolved either way).
    static let movedIn = "moved into production"
    /// What it counts when an unchanged path isn't production now and the
    /// base held it as production, with rows (the guard's antecedent: its
    /// rows are dropped, and an edited one's are dropped either way).
    static let movedOut = "moved out of production"
    /// What it counts when the results are complete.
    static let complete = "complete"
    /// What it counts when they aren't.
    static let incomplete = "incomplete"
    /// What it counts when a path the base held unlisted stays unlisted.
    static let staysUnlisted = "held unlisted stays unlisted"
    /// What it counts when a production path one of whose rows has no
    /// hash is otherwise unchanged.
    static let hashless = "unchanged with a hashless row"
    /// What it counts when a path is renamed in case.
    static let caseRenamed = "case renamed"
    /// What it counts when `Café.swift` is respelled.
    static let respelled = "respelled"
    /// What it counts when a path the base lists deleted is in the new tree.
    static let readded = "listed deleted, in the new tree"
    /// What it counts when a test path the selection holds is marked.
    static let changedTest = "selected test marked"
    /// What it counts when a deleted test path is marked.
    static let deletedTest = "deleted test marked"
    /// What it counts when the new tree holds a file that isn't Swift.
    static let notSwift = "not Swift"

    /// The classes the property requires to have fired.
    static let required = MergeModel.Outcome.allCases.filter { $0 != .retested }.map(label)
        + [rowsOnly, reclassed, movedIn, movedOut, complete, incomplete]

    /// The cases M1 draws.
    static let cases = zip(
        zip(
            Gen<Int>.value(in: 0...(treeChoices - 1)),
            Gen<Int>.value(in: 0...(heldChoices - 1)),
            Gen<Int>.value(in: 0...(selectChoices - 1))
        )
        .map { tree, held, select in Decision(tree: tree, held: held, select: select) }
        .array(of: MergeSlot.allCases.count),
        Gen<Int>.value(in: 0...largestPick),
        Gen<Int>.value(in: 0...(rowKeyCount - 1)).array(of: rowKeyCount),
        Gen<Int>.value(in: 0...(MergeSlot.allCases.count - 1)).array(of: MergeSlot.allCases.count)
    )
    .map { decisions, local, rowKeys, selectionKeys in
        mergeCase(decisions: decisions, local: local, rowKeys: rowKeys, selectionKeys: selectionKeys)
    }

    /// What a case counts when the model gives a path `outcome`.
    static func label(_ outcome: MergeModel.Outcome) -> String {
        "outcome \(outcome.rawValue)"
    }

    /// The case `decisions` (one per path, in `MergeSlot` order), `local`,
    /// `rowKeys` and `selectionKeys` make.
    static func mergeCase(
        decisions: [Decision],
        local: Int,
        rowKeys: [Int],
        selectionKeys: [Int]
    ) -> MergeCase {
        var tree: [MergeSlot: MergeSlot.TreeCommand] = [:]
        var held: [MergeSlot: MergeSlot.HeldCommand] = [:]
        var selected: Set<MergeSlot> = []
        for (slot, decision) in zip(MergeSlot.allCases, decisions) {
            tree[slot] = pick(decision.tree, none: treeNone, among: slot.treeCommands)
            held[slot] = pick(decision.held, none: heldNone, among: slot.heldCommands)
            if decision.select == selectChoices - 1 {
                selected.insert(slot)
            }
        }
        return MergeCase(
            tree: tree,
            held: held,
            selected: selected,
            local: local,
            rowKeys: rowKeys,
            selectionKeys: selectionKeys
        )
    }

    /// The command `decision` picks among `commands`: none below `none` or
    /// when there are none, else the one its excess names, modulo their
    /// count.
    static func pick<Command>(_ decision: Int, none: Int, among commands: [Command]) -> Command? {
        guard decision >= none, commands.isEmpty == false else {
            return nil
        }
        return commands[(decision - none) % commands.count]
    }

    /// The classes `input`, applied as `run`, falls in.
    static func labels(of input: MergeCase, in run: MergeBase.Run) -> [String] {
        let states = Array(run.states.values)
        let outcomes = Set(states.compactMap(MergeModel.outcome))
        let entries = states.compactMap(MergeModel.entry)
        let classes = [
            (states.contains { MergeModel.outcome(of: $0) == nil && $0.rows > 0 }, rowsOnly),
            (input.held.values.contains(.reclass), reclassed),
            (states.contains { isMoved($0, into: true) }, movedIn),
            (states.contains { isMoved($0, into: false) }, movedOut),
            (MergeModel.isComplete(states, results: nil), complete),
            (MergeModel.isComplete(states, results: nil) == false, incomplete),
            (states.contains(where: staysUnlisted), staysUnlisted),
            (states.contains(where: isHashless), hashless),
            (input.tree.values.contains(.caseRename), caseRenamed),
            (input.tree.values.contains(.respell), respelled),
            (states.contains { $0.listed?.disposition == .deleted && $0.current != nil }, readded),
            (entries.contains { $0.marked && $0.disposition != .deleted }, changedTest),
            (entries.contains { $0.marked && $0.disposition == .deleted }, deletedTest),
            (input.tree[.notes] == .add, notSwift)
        ]
        return MergeModel.Outcome.allCases.filter(outcomes.contains).map(label)
            + classes.filter(\.0).map(\.1)
    }

    /// Whether `state` is of a path unchanged since the base whose class
    /// moved: into production (`into`), the base holding it untested, or
    /// out of it, the base holding it as production with rows.
    private static func isMoved(_ state: MergeModel.PathState, into: Bool) -> Bool {
        guard let held = MergeModel.treeEntry(state), let current = state.current, held.sha256 == current.sha256 else {
            return false
        }
        let heldAsProduction = MergeModel.productionDispositions.contains(held.disposition)
        let isProduction = state.currentClass == .production
        return into
            ? isProduction && heldAsProduction == false
            : heldAsProduction && isProduction == false && state.rows > 0
    }

    /// Whether `state` is of a carried path the base held unlisted.
    private static func staysUnlisted(_ state: MergeModel.PathState) -> Bool {
        MergeModel.outcome(of: state).map { MergeModel.disposition(of: $0, in: state) } == .unlisted
            && MergeModel.outcome(of: state) == .carried
    }

    /// Whether `state` is of a production path unchanged since a base that
    /// held it as production, one of whose rows has no hash.
    private static func isHashless(_ state: MergeModel.PathState) -> Bool {
        guard let held = MergeModel.treeEntry(state), let current = state.current else {
            return false
        }
        return state.hashlessRows > 0 && state.currentClass == .production && held.sha256 == current.sha256
            && MergeModel.productionDispositions.contains(held.disposition)
    }
}
