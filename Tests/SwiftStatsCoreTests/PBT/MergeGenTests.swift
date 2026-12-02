import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M1 draws (test design §5.2, D14): the base as the commands expect
/// it, each command changing the merge's inputs as its precondition says,
/// the locality edit and the reordering keeping what the model sees, and,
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
        "add": 1_490,
        "caseRename": 774,
        "delete": 947,
        "edit": 973,
        "heldDeleted": 1_039,
        "heldUnlisted": 504,
        "reclass": 1_484,
        "respell": 48,
        "rowsOnly": 507,
        "select": 4_781,
        "stripHash": 515
    ]
    /// How often each class occurs in the thousand cases.
    static let classCounts = [
        MergeGen.label(.carried): 1_000,
        MergeGen.label(.deleted): 819,
        MergeGen.label(.unlisted): 885,
        MergeGen.label(.unresolved): 841,
        MergeGen.label(.untested): 923,
        MergeGen.rowsOnly: 397,
        MergeGen.reclassed: 799,
        MergeGen.movedIn: 328,
        MergeGen.movedOut: 522,
        MergeGen.complete: 159,
        MergeGen.incomplete: 841,
        MergeGen.staysUnlisted: 258,
        MergeGen.hashless: 341,
        MergeGen.caseRenamed: 541,
        MergeGen.respelled: 48,
        MergeGen.readded: 246,
        MergeGen.changedTest: 665,
        MergeGen.deletedTest: 530,
        MergeGen.notSwift: 242
    ]

    /// The bytes of each path `tree` spells: a `String` key compares
    /// canonically, so only its bytes tell a respelling.
    static func spellings(_ tree: [String: String]) -> Set<[UInt8]> {
        Set(tree.keys.map { Array($0.utf8) })
    }

    @Test("""
        the base lists every file of the recorded run and a file of an accented name, spelled decomposed; \
        production files are tested by its one run with two rows each, the accented one with one, the others \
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
        let cafe = try #require(base.file(of: .cafe))
        #expect(Array(cafe.path.utf8) == Array(MergeSlot.decomposedCafe.utf8))
        #expect(MergeModel.precedes(MergeSlot.caff.path, cafe.path))
        #expect(Array(cafe.path.utf8).lexicographicallyPrecedes(Array(MergeSlot.caff.path.utf8)))
        #expect(base.report.files.count == MergeSlot.allCases.count { $0.isHeld })
    }

    @Test("""
        each command of each path changes the merge's inputs as its precondition says, a path moved out of \
        production holds one row with its hash, a case-only rename changes only the file name's case, a \
        respelling keeps the path in NFC, and no command gives the locality hash
        """)
    func commands() throws {
        let base = try MergeBase.shared()
        let plain = base.applying(MergeCase.unchanged)
        for slot in MergeSlot.allCases {
            for command in slot.treeCommands {
                let run = base.applying(MergeCase.commands(tree: [slot: command], held: [:], selected: []))
                let respelled = Self.spellings(run.changes.tree) != Self.spellings(plain.changes.tree)
                #expect(run.changes != plain.changes || run.base != plain.base || respelled, "\(command) \(slot)")
                #expect(run.changes.tree.values.contains(MergeBase.localHash) == false)
            }
            for command in slot.heldCommands {
                let run = base.applying(MergeCase.commands(tree: [:], held: [slot: command], selected: []))
                #expect(run.base != plain.base, "\(command) \(slot)")
                let pathClass = MergeModel.pathClass(slot.path, targets: MappingHarness.mutationTargets)
                if command == .reclass, pathClass != .production {
                    let moved = run.base.report.mutants.filter { $0.path == slot.path }
                    let hash = base.file(of: slot)?.sha256
                    #expect(moved.count == 1 && moved.allSatisfy { $0.fileSHA256 == hash }, "\(slot)")
                }
            }
            let selected = base.applying(MergeCase.commands(tree: [:], held: [:], selected: [slot]))
            #expect(selected.changes.selection.count == 1, "\(slot)")
            #expect(slot.caseRenamed.lowercased() == slot.path.lowercased())
        }
        #expect(MergeModel.normal(MergeSlot.decomposedCafe) == MergeModel.normal(MergeSlot.precomposedCafe))
        #expect(MergeSlot.signs.caseRenamed == "Sources/Core/signs.swift")
    }

    @Test("""
        the locality edit changes exactly the picked path's hash, and reordering the rows and the selection changes \
        neither the model's states nor what the base and selection hold
        """)
    func localityAndOrder() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (5, 6, 7, 8))
        for _ in 0..<Self.draws / 10 {
            let input = try MergeGen.cases.run(using: &random, limit: 1)
            let run = base.applying(input)
            let changed = run.states.keys.filter { run.states[$0] != run.localStates[$0] }
            #expect(changed == [run.localPath].compactMap(\.self), "\(input.testDescription)")
            #expect(run.localPath.flatMap { run.localStates[$0]?.current?.sha256 } == MergeBase.localHash)
            #expect(Set(run.reordered.report.mutants) == Set(run.base.report.mutants))
            #expect(run.reordered.report.files == run.base.report.files)
            #expect(Set(run.reorderedChanges.selection) == Set(run.changes.selection))
            #expect(run.reorderedChanges.tree == run.changes.tree)
        }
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
            for label in MergeGen.labels(of: input, in: base.applying(input)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(commands == Self.commandCounts)
        #expect(counts == Self.classCounts)
    }
}
