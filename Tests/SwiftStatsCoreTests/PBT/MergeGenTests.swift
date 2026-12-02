import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M1 draws (test design §5.2, D14): the base as the commands expect
/// it, each command changing the merge's inputs as its precondition says,
/// a drawn results file reading back as drawn, the locality edit and the
/// reordering keeping what the model sees, and,
/// from a fixed seed, how often a case holds each command and falls in
/// each class the property tallies. The counts hold under this engine's
/// generator code and this standard library; a change to either, or to
/// `MergeSlot`'s commands or `MergeGen`'s ranges, redraws them.
@Suite("Mutation merge draws")
struct MergeGenTests {
    /// The cases the meta-test draws: design D14's thousand.
    static let draws = 1_000
    /// How often each command occurs in the thousand cases.
    static let commandCounts = [
        "add": 560,
        "caseRename": 281,
        "choose": 3_052,
        "delete": 384,
        "edit": 338,
        "heldDeleted": 949,
        "heldRows": 508,
        "heldUnlisted": 536,
        "reclass": 1_078,
        "respell": 203,
        "retest": 972,
        "retestUncovered": 1_013,
        "rowsOnly": 191,
        "select": 4_745,
        "stripHash": 530
    ]
    /// How often each class occurs in the thousand cases.
    static let classCounts = [
        MergeGen.label(.carried): 1_000,
        MergeGen.label(.deleted): 468,
        MergeGen.label(.retested): 516,
        MergeGen.label(.unlisted): 429,
        MergeGen.label(.unresolved): 497,
        MergeGen.label(.untested): 663,
        MergeGen.placedAnew: 617,
        MergeGen.rowsOnly: 149,
        MergeGen.freshRowsOnly: 20,
        MergeGen.reclassed: 690,
        MergeGen.movedIn: 225,
        MergeGen.movedOut: 377,
        MergeGen.completeWithout: 163,
        MergeGen.completeWith: 165,
        MergeGen.incomplete: 672,
        MergeGen.retestedByLine: 444,
        MergeGen.retestedUncovered: 455,
        MergeGen.retestedChosen: 466,
        MergeGen.retestedUnchanged: 516,
        MergeGen.chosenOther: 142,
        MergeGen.selectedWithResults: 206,
        MergeGen.incompleteResults: 175,
        MergeGen.withResults: 516,
        MergeGen.withoutResults: 484,
        MergeGen.staysUnlisted: 208,
        MergeGen.hashless: 217,
        MergeGen.caseRenamed: 242,
        MergeGen.respelled: 203,
        MergeGen.readded: 79,
        MergeGen.changedTest: 673,
        MergeGen.deletedTest: 217,
        MergeGen.notSwift: 88
    ]

    /// The bytes of each path `tree` spells: a `String` key compares
    /// canonically, so only its bytes tell a respelling.
    static func spellings(_ tree: [String: String]) -> Set<[UInt8]> {
        Set(tree.keys.map { Array($0.utf8) })
    }

    @Test("""
        the base lists every file of the recorded run and a file of an accented name, spelled decomposed; \
        production files are tested by its one run with two rows each, the accented one with one, reused, the others \
        untested with none; the paths the commands add are absent, and the results complete
        """)
    func base() throws {
        let base = try MergeBase.shared()
        #expect(base.report.complete && base.report.runs.map(\.ordinal) == [0])
        for slot in MergeSlot.allCases {
            let file = base.file(of: slot)
            let rows = base.rows(of: slot)
            let pathClass = MergeModel.pathClass(slot.path, targets: MappingHarness.mutationTargets)
            switch (slot.isHeld, pathClass) {
            case (false, _):
                #expect(file == nil && rows.isEmpty, "\(slot)")

            case (true, .production):
                #expect(file?.disposition == .tested && file?.run == 0, "\(slot)")
                #expect(rows.count == (slot == .cafe ? 1 : MergeBase.rowsPerFile), "\(slot)")
                #expect(rows.allSatisfy { $0.fileSHA256 != nil && $0.fileSHA256 == file?.sha256 }, "\(slot)")

            case (true, _):
                #expect(file?.disposition == .untested && file?.run == nil && rows.isEmpty, "\(slot)")
            }
        }
        let reused = base.report.mutants.filter(\.reused).map(\.path)
        #expect(reused == [MergeSlot.decomposedCafe])
        let cafe = try #require(base.file(of: .cafe))
        #expect(Array(cafe.path.utf8) == Array(MergeSlot.decomposedCafe.utf8))
        #expect(MergeModel.precedes(MergeSlot.caff.path, cafe.path))
        #expect(Array(cafe.path.utf8).lexicographicallyPrecedes(Array(MergeSlot.caff.path.utf8)))
        #expect(base.report.files.count == MergeSlot.allCases.count { $0.isHeld })
    }

    @Test("""
        each command of each path changes the merge's inputs as its precondition says, a path moved out of \
        production holds one row with its hash, a path held with rows holds one with its hash, untested, a \
        case-only rename changes only the file name's case, a respelling keeps the path in NFC, and no command \
        gives the locality hash
        """)
    func commands() throws {
        let base = try MergeBase.shared()
        let plain = try base.applying(MergeCase.unchanged)
        for slot in MergeSlot.allCases {
            for command in slot.treeCommands {
                let run = try base.applying(MergeCase.commands(tree: [slot: command], held: [:], selected: []))
                let respelled = Self.spellings(run.changes.tree) != Self.spellings(plain.changes.tree)
                #expect(run.changes != plain.changes || run.base != plain.base || respelled, "\(command) \(slot)")
                #expect(run.changes.tree.values.contains(MergeBase.localHash) == false)
            }
            for command in slot.heldCommands {
                let run = try base.applying(MergeCase.commands(tree: [:], held: [slot: command], selected: []))
                #expect(run.base != plain.base, "\(command) \(slot)")
                let pathClass = MergeModel.pathClass(slot.path, targets: MappingHarness.mutationTargets)
                if command == .reclass || command == .heldRows, pathClass != .production {
                    let moved = run.base.report.mutants.filter { $0.path == slot.path }
                    let hash = base.file(of: slot)?.sha256
                    #expect(moved.count == 1 && moved.allSatisfy { $0.fileSHA256 == hash }, "\(slot)")
                    let entry = run.base.report.files.first { $0.path == slot.path }
                    #expect(entry?.disposition == (command == .reclass ? .tested : .untested), "\(slot)")
                }
            }
            let selected = try base.applying(MergeCase.commands(tree: [:], held: [:], selected: [slot]))
            #expect(selected.changes.selection.count == 1, "\(slot)")
            let tree: [MergeSlot: MergeSlot.TreeCommand] = slot.isHeld ? [:] : [slot: .add]
            let empty = MergeCase.Results(complete: true, commands: [:])
            let unrecorded = try base.applying(MergeCase.commands(tree: tree, held: [:], selected: [], results: empty))
            for command in slot.resultCommands(after: tree[slot]) {
                let results = MergeCase.Results(complete: true, commands: [slot: command])
                let run = try base.applying(MergeCase.commands(tree: tree, held: [:], selected: [], results: results))
                let changed = run.results != unrecorded.results && run.runResults != unrecorded.runResults
                #expect(changed, "\(command) \(slot)")
            }
            #expect(slot.caseRenamed.lowercased() == slot.path.lowercased())
        }
        #expect(MergeModel.normal(MergeSlot.decomposedCafe) == MergeModel.normal(MergeSlot.precomposedCafe))
        #expect(MergeSlot.signs.caseRenamed == "Sources/Core/signs.swift")
    }

    @Test("""
        a production path held as rows only takes a fresh result of either kind, a key on its path the new tree \
        lacks, and no choice; any other path held as rows only takes none
        """)
    func rowsOnlyResults() throws {
        let base = try MergeBase.shared()
        for slot in MergeSlot.allCases where slot.treeCommands.contains(.rowsOnly) {
            let commands = slot.resultCommands(after: .rowsOnly)
            #expect(commands == (slot.isProduction ? [.retest, .retestUncovered] : []), "\(slot)")
            for command in commands {
                let results = MergeCase.Results(complete: true, commands: [slot: command])
                let input = MergeCase.commands(tree: [slot: .rowsOnly], held: [:], selected: [], results: results)
                let run = try base.applying(input)
                let normal = MergeModel.normal(slot.path)
                #expect(run.fresh.map { MergeModel.normal($0.path) } == [normal], "\(command) \(slot)")
                #expect(run.tree.keys.contains { MergeModel.normal($0) == normal } == false, "\(slot)")
                #expect(run.states[normal]?.fresh == true && run.states[normal]?.rows ?? 0 > 0, "\(slot)")
            }
        }
    }

    @Test("""
        the locality edit changes exactly the picked path's hash, in the results file too, and reordering the rows \
        and the selection changes neither the model's states nor what the base and selection hold
        """)
    func localityAndOrder() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (5, 6, 7, 8))
        for _ in 0..<Self.draws / 10 {
            let input = try MergeGen.cases.run(using: &random, limit: 1)
            let run = try base.applying(input)
            let changed = run.states.keys.filter { run.states[$0] != run.localStates[$0] }
            #expect(changed == [run.localPath].compactMap(\.self), "\(input.testDescription)")
            #expect(run.localPath.flatMap { run.localStates[$0]?.current?.sha256 } == MergeBase.localHash)
            #expect(Set(run.reordered.report.mutants) == Set(run.base.report.mutants))
            #expect(run.reordered.report.files == run.base.report.files)
            #expect(Set(run.reorderedChanges.selection) == Set(run.changes.selection))
            #expect(run.reorderedChanges.tree == run.changes.tree)
            if let results = run.results, let local = run.localResults {
                let edited = Set(results.tree.keys).union(local.tree.keys).filter { results.tree[$0] != local.tree[$0] }
                #expect(edited.map(MergeModel.normal) == [run.localPath].compactMap(\.self))
                #expect(local.mutants.map(\.key) == results.mutants.map(\.key))
                #expect(local.facts.since?.files.map(\.path) == results.facts.since?.files.map(\.path))
            }
        }
    }

    @Test("""
        a drawn results file reads back as drawn: its tree is the new tree, spelled byte for byte, its mutants are \
        the retested keys, those retested uncovered not covered, its choice the chosen paths, and it is complete \
        exactly when drawn so; the copy's tree is then empty
        """)
    func resultsFile() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (9, 10, 11, 12))
        var read = 0
        for _ in 0..<Self.draws / 10 {
            let input = try MergeGen.cases.run(using: &random, limit: 1)
            let run = try base.applying(input)
            guard let results = run.results, let drawn = input.results, let model = run.runResults else {
                #expect(run.results == nil && run.runResults == nil && run.changes.tree == run.tree)
                continue
            }
            read += 1
            #expect(Self.spellings(results.tree) == Self.spellings(run.tree) && run.changes.tree.isEmpty)
            #expect(results.mutants.map(\.key) == run.fresh.sorted(), "\(input.testDescription)")
            let uncovered = drawn.commands.values.count { $0 == .retestUncovered }
            #expect(results.mutants.count { $0.verdict == .notCovered } == uncovered)
            let chosen = results.facts.since?.files.map { Array($0.path.utf8) }
            #expect(chosen == model.chosen.sorted().map { Array($0.utf8) })
            #expect(results.complete == drawn.complete && model.complete == drawn.complete)
            #expect(run.localResults?.tree.count == results.tree.count)
        }
        #expect(read > 0)
    }

    @Test("a thousand cases reach each command and each class of the merge model an exact number of times")
    func classes() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var commands: [String: Int] = [:]
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try MergeGen.cases.run(using: &random, limit: 1)
            for command in input.tree.values {
                commands[command.rawValue, default: 0] += 1
            }
            for command in input.held.values {
                commands[command.rawValue, default: 0] += 1
            }
            commands["select", default: 0] += input.selected.count
            for command in input.results.map({ Array($0.commands.values) }) ?? [] {
                commands[command.rawValue, default: 0] += 1
            }
            for label in MergeGen.labels(of: input, in: try base.applying(input)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(commands == Self.commandCounts)
        #expect(counts == Self.classCounts)
    }
}
