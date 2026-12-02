//
//  MergeGen.swift
//  SwiftStatsCoreTests
//
//  What M1 draws (test design §5.2, D14): for each path, at most one
//  command of the new tree and one of the base among those whose
//  preconditions it meets (`MergeSlot`), whether SwiftMutator's selection
//  holds it, and at most one command of a results file; whether the run
//  wrote a results file, complete or not (tree commands are rarer when it
//  wrote none; `Café.swift`, the one path a respelling acts on, takes one
//  more often); the locality check's pick; and the keys reordering the
//  base's rows and the selection. Each decision shrinks toward no command,
//  no selection, no results file and no reordering. And the classes a case
//  falls in, which `MergeGenTests` counts exactly and the property
//  tallies: each of the six outcomes, each way a path is retested (a
//  mutant line, a not-covered mutant, chosen alone) and an unchanged path
//  retested, a chosen path that isn't production keeping the rows the
//  model carries, a selected production path not retested with results,
//  incomplete results with nothing unresolved, the rows kept for a path in
//  neither tree (and the rows dropped for one the run has a mutant in), a
//  kept row whose base placement this scan's records don't give (the
//  merge must place it again), a reclassed path (and an unchanged one moved into production or out of
//  it), complete merges without a results file and with one, incomplete
//  merges, a respelling (the one command whose new tree spells a base path
//  in another Unicode form), and rarer shapes the meta-test counts too (a
//  case-only rename, a path the base lists deleted added again, a marked
//  test path).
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
        /// Its results file command, read by `pick(_:none:among:)`.
        let result: Int
    }

    /// The values a path's tree decision takes. Forced: the values that
    /// mean a command (24 with a results file, 12 without) are multiples
    /// of 12, the least common multiple of every path's count of tree
    /// commands (1 to 4), so each command is equally likely.
    static let treeChoices = 192
    /// The tree decisions meaning no command when the run wrote a results
    /// file: seven in eight. Assumed: about two tree commands a case (of
    /// nineteen paths), beside the paths the file retests, leave nothing
    /// unresolved in about three cases in five, so complete merges with
    /// results and incomplete results with nothing unresolved each fire in
    /// about one case in six.
    static let treeNone = 168
    /// The tree decisions meaning no command when the run wrote none:
    /// fifteen in sixteen. Assumed: nothing retests a path there, and its
    /// base commands alone leave a path unresolved in about one case in
    /// two, so about one tree command a case is what leaves complete
    /// merges without results firing in about one case in six too.
    static let treeNoneWithout = 180
    /// The least tree decision of `Café.swift` that means a respelling
    /// beside its commands: from here up to the values meaning a command,
    /// its decision respells it. Assumed: the respelling is the only draw
    /// whose new tree spells a base path in another form than the base,
    /// and among `Café.swift`'s four commands it fired in 20 cases of
    /// 1,000; turning 28 (with results) or 40 (without) of its 168 or 180
    /// values that mean no command into a respelling makes it fire in about
    /// one case in five. A respelling keeps the path's bytes, so the
    /// path stays carried as with no command, and no other path's draw
    /// changes.
    static let cafeRespellFrom = 140
    /// The values a path's base decision takes, every path's count of base
    /// commands (0, 1, 2 or 3) dividing the 6 that mean one.
    static let heldChoices = 30
    /// The base decisions meaning no command: four in five (assumed, as
    /// for the tree's).
    static let heldNone = 24
    /// The values a path's selection decision takes: one in four selects
    /// (assumed, as for the tree's).
    static let selectChoices = 4
    /// The values a path's results file decision takes. Assumed: the six
    /// that mean a command go to the path's commands in turn, so a
    /// production path is retested by a line, retested by a not-covered
    /// mutant and chosen alone in two of them each, and any other Swift
    /// path is chosen in all six.
    static let resultChoices = 8
    /// The results decisions meaning no command: two in eight. Assumed: a
    /// path a results file records three times in four leaves few
    /// production paths unresolved, and chooses a path that isn't
    /// production and keeps its rows in about one case in six.
    static let resultNone = 2
    /// The results decisions meaning no command on a production path held
    /// as rows only: six in eight, a mutant line and a not-covered mutant
    /// taking one each. Assumed: a fresh result on such a path drops the
    /// rows it would keep, so recording one only one time in four keeps a
    /// path in neither tree keeping its rows (a required class) about as
    /// common with results as without, and still draws its rows dropped
    /// for the run's in about one case in fifty.
    static let rowsOnlyResultNone = 6
    /// The values the case's results decision takes: below `resultsNone`
    /// no results file, at it a complete one, above it an incomplete one.
    static let resultsChoices = 4
    /// The results decisions meaning no results file: one in two, a
    /// complete file and an incomplete one taking one in four each.
    /// Assumed: complete merges are rarer without results (nothing
    /// retests a path), so the cases without a file outnumber each kind
    /// of file.
    static let resultsNone = 2
    /// How many keys reorder the base's rows. Forced: at least the base's
    /// rows, two per production file, one for `Café.swift` and one for each
    /// of the five paths that aren't production a reclass or `heldRows`
    /// can give a row.
    static let rowKeyCount = 20
    /// The largest raw pick of the locality path. Forced: a pick is read
    /// modulo at most 20 paths, and 65,536 values keep that within about
    /// one part in three thousand of uniform.
    static let largestPick = 65_535

    /// What a case counts when a path in neither tree keeps its rows.
    static let rowsOnly = "rows only"
    /// What a case counts when a path in neither tree with base rows has a
    /// mutant of the run (its rows are the run's, `isRowsOnly`).
    static let freshRowsOnly = "rows only, retested"
    /// What it counts when a row the merge keeps holds a placement its
    /// mapper doesn't give it on this scan's records (`Café.swift`'s copied
    /// row, a reclassed or held row copied to another path, a hashless row
    /// of a path in neither tree), so placing it again changes it.
    static let placedAnew = "kept row placed anew"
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
    /// What it counts when the results are complete and the run wrote no
    /// results file.
    static let completeWithout = "complete, no results file"
    /// What it counts when they are complete and the run wrote one.
    static let completeWith = "complete, with results file"
    /// What it counts when they aren't complete.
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
    /// What it counts when a production path is retested by a mutant line.
    static let retestedByLine = "retested by a mutant line"
    /// What it counts when a production path is retested by a not-covered
    /// mutant alone.
    static let retestedUncovered = "retested by a not-covered mutant"
    /// What it counts when a production path is retested as chosen alone.
    static let retestedChosen = "retested as chosen alone"
    /// What it counts when a retested path is unchanged since the base (the
    /// antecedent of retesting before carrying).
    static let retestedUnchanged = "retested, unchanged"
    /// What it counts when the run chose a path that isn't production and
    /// that keeps base rows the model carries (the antecedent of choosing
    /// retesting production paths only: a chosen path that isn't
    /// production and has no rows to keep is untested either way).
    static let chosenOther = "chosen, not production, rows carried"
    /// What it counts when the selection holds a production path that a
    /// run with results didn't retest (the antecedent of unlisting only
    /// without results).
    static let selectedWithResults = "selected production path, with results"
    /// What it counts when the results are incomplete and no path is
    /// unresolved (the antecedent of the results' own completeness).
    static let incompleteResults = "incomplete results, nothing unresolved"
    /// What it counts when the run wrote a results file.
    static let withResults = "results file"
    /// What it counts when it wrote none.
    static let withoutResults = "no results file"

    /// The required classes only a run that wrote a results file reaches.
    static let resultsOnly: Set<String> = [
        label(.retested), retestedByLine, retestedUncovered, retestedChosen, retestedUnchanged, chosenOther,
        selectedWithResults, incompleteResults, completeWith
    ]

    /// The classes the property requires to have fired.
    static let required = MergeModel.Outcome.allCases.map(label)
        + [rowsOnly, reclassed, movedIn, movedOut, completeWithout, completeWith, incomplete]
        + [retestedByLine, retestedUncovered, retestedChosen, retestedUnchanged, chosenOther]
        + [selectedWithResults, incompleteResults, respelled, placedAnew]

    /// The cases M1 draws.
    static let cases = zip(
        zip(
            Gen<Int>.value(in: 0...(treeChoices - 1)),
            Gen<Int>.value(in: 0...(heldChoices - 1)),
            Gen<Int>.value(in: 0...(selectChoices - 1)),
            Gen<Int>.value(in: 0...(resultChoices - 1))
        )
        .map { tree, held, select, result in Decision(tree: tree, held: held, select: select, result: result) }
        .array(of: MergeSlot.allCases.count),
        Gen<Int>.value(in: 0...(resultsChoices - 1)),
        Gen<Int>.value(in: 0...largestPick),
        Gen<Int>.value(in: 0...(rowKeyCount - 1)).array(of: rowKeyCount),
        Gen<Int>.value(in: 0...(MergeSlot.allCases.count - 1)).array(of: MergeSlot.allCases.count)
    )
    .map { decisions, results, local, rowKeys, selectionKeys in
        mergeCase(
            decisions: decisions,
            results: results,
            local: local,
            rowKeys: rowKeys,
            selectionKeys: selectionKeys
        )
    }

    /// What a case counts when the model gives a path `outcome`.
    static func label(_ outcome: MergeModel.Outcome) -> String {
        "outcome \(outcome.rawValue)"
    }

    /// The case `decisions` (one per path, in `MergeSlot` order), `results`
    /// (below `resultsNone`: no results file; at it: complete; else
    /// incomplete), `local`, `rowKeys` and `selectionKeys` make.
    static func mergeCase(
        decisions: [Decision],
        results: Int,
        local: Int,
        rowKeys: [Int],
        selectionKeys: [Int]
    ) -> MergeCase {
        var tree: [MergeSlot: MergeSlot.TreeCommand] = [:]
        var held: [MergeSlot: MergeSlot.HeldCommand] = [:]
        var selected: Set<MergeSlot> = []
        var recorded: [MergeSlot: MergeSlot.ResultCommand] = [:]
        let wroteResults = results >= resultsNone
        for (slot, decision) in zip(MergeSlot.allCases, decisions) {
            let unchanged = wroteResults ? treeNone : treeNoneWithout
            let respells = slot == .cafe && (cafeRespellFrom..<unchanged).contains(decision.tree)
            let command = respells ? .respell : pick(decision.tree, none: unchanged, among: slot.treeCommands)
            tree[slot] = command
            held[slot] = pick(decision.held, none: heldNone, among: slot.heldCommands)
            if decision.select == selectChoices - 1 {
                selected.insert(slot)
            }
            let none = command == .rowsOnly ? rowsOnlyResultNone : resultNone
            recorded[slot] = pick(decision.result, none: none, among: slot.resultCommands(after: command))
        }
        return MergeCase(
            tree: tree,
            held: held,
            selected: selected,
            results: wroteResults ? MergeCase.Results(complete: results == resultsNone, commands: recorded) : nil,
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
        let isComplete = MergeModel.isComplete(states, results: run.runResults)
        let recorded = input.results.map { results in
            results.commands.filter { input.tree[$0.key] != .rowsOnly }.map(\.value)
        } ?? []
        let classes = [
            (states.contains { MergeModel.outcome(of: $0) == nil && $0.rows > 0 && $0.fresh == false }, rowsOnly),
            (states.contains { MergeModel.outcome(of: $0) == nil && $0.rows > 0 && $0.fresh }, freshRowsOnly),
            (run.placesKeptRowAnew, placedAnew),
            (input.held.values.contains(.reclass), reclassed),
            (states.contains { isMoved($0, into: true) }, movedIn),
            (states.contains { isMoved($0, into: false) }, movedOut),
            (isComplete && input.results == nil, completeWithout),
            (isComplete && input.results != nil, completeWith),
            (isComplete == false, incomplete),
            (recorded.contains(.retest), retestedByLine),
            (recorded.contains(.retestUncovered), retestedUncovered),
            (states.contains { $0.chosen && $0.currentClass == .production }, retestedChosen),
            (states.contains(where: isRetestedUnchanged), retestedUnchanged),
            (states.contains(where: isChosenOther), chosenOther),
            (states.contains(where: isSelectedWithResults), selectedWithResults),
            (input.results?.complete == false && outcomes.contains(.unresolved) == false, incompleteResults),
            (input.results != nil, withResults),
            (input.results == nil, withoutResults),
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

    /// Whether the merge decides whether to carry the path in `state`: a
    /// path of the new tree neither retested nor unlisted.
    private static func reachesCarry(_ state: MergeModel.PathState) -> Bool {
        let outcome = MergeModel.outcome(of: state)
        return state.current != nil && outcome != .retested && outcome != .unlisted
    }

    /// Whether `state` is of a retested path whose hash is the base's.
    private static func isRetestedUnchanged(_ state: MergeModel.PathState) -> Bool {
        MergeModel.outcome(of: state) == .retested && MergeModel.treeEntry(state)?.sha256 == state.current?.sha256
    }

    /// Whether `state` is of a chosen path that isn't production and keeps
    /// base rows the model carries.
    private static func isChosenOther(_ state: MergeModel.PathState) -> Bool {
        state.chosen && state.currentClass != .production && state.rows > 0
            && MergeModel.outcome(of: state) == .carried
    }

    /// Whether `state` is of a production path the selection holds that a
    /// run with results didn't retest.
    private static func isSelectedWithResults(_ state: MergeModel.PathState) -> Bool {
        state.ranWithResults && state.selected && state.currentClass == .production
            && MergeModel.outcome(of: state) != .retested
    }

    /// Whether `state` is of a path unchanged since the base whose class
    /// moved, and whose carrying the merge decides: into production
    /// (`into`), the base holding it untested, or out of it, the base
    /// holding it as production with rows.
    private static func isMoved(_ state: MergeModel.PathState, into: Bool) -> Bool {
        guard let held = MergeModel.treeEntry(state), let current = state.current, held.sha256 == current.sha256,
              reachesCarry(state) else {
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
    /// held it as production, one of whose rows has no hash, and whose
    /// carrying the merge decides.
    private static func isHashless(_ state: MergeModel.PathState) -> Bool {
        guard let held = MergeModel.treeEntry(state), let current = state.current, reachesCarry(state) else {
            return false
        }
        return state.hashlessRows > 0 && state.currentClass == .production && held.sha256 == current.sha256
            && MergeModel.productionDispositions.contains(held.disposition)
    }
}
