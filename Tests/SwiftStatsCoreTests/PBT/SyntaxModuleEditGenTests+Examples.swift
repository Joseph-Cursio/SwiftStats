//
//  SyntaxModuleEditGenTests+Examples.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the rename: the
//  vetting refuses each kind of name it names, with its reason (a platform
//  type found only in the bundled table, one only in the fixture table,
//  and an XCTest name among them), and lets fresh names through; a target
//  rename is refused for each of its reasons; the "simple name under two
//  parents" sub-branch gives one name to two nested types under different
//  parents, and refuses a pair one inside the other; the "name re-spelled
//  in NFD" sub-branch spells a name in NFC before and in NFD after, and
//  the pool's NFC spelling of it is refused; a rename reorders two cycles
//  of one size, or doesn't, as its new names say, compared by their
//  scalars; and a rename's cycle classes read the edge model, so a cycle
//  through a `private` type from its own file counts.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleEditGenTests {
    /// A draft of one target, one file, the struct slots of `parents` held
    /// (each a slot's offset and its parent's; its own offset for none),
    /// and `references` between them, stored: nothing else.
    static func handBuilt(parents: [Int: Int], references: [(Int, Int)]) -> SyntaxModuleDraft {
        let slots = (0..<SyntaxModuleGen.poolSize).map { place in
            SyntaxModuleDraft.Slot(
                present: parents[place] != nil,
                kind: .structType,
                file: 0,
                parent: parents[place] ?? place,
                inExtension: false,
                fileScoped: false
            )
        }
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: slots,
            references: references.map { SyntaxModuleDraft.Reference(source: $0.0, target: $0.1, form: .stored) },
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [],
            shadow: .absent
        )
    }

    /// A draw renaming the slots of `pool` from the pool, by place and
    /// name, with the two sub-branches as given and no target renamed.
    static func draw(
        pool: [Int: String],
        shared: SyntaxModuleEditGen.Pick,
        nfd: SyntaxModuleEditGen.Pick
    ) -> SyntaxModuleEditGen.RenameDraw {
        let places = 0..<SyntaxModuleGen.poolSize
        return SyntaxModuleEditGen.RenameDraw(
            renamed: places.map { pool[$0] != nil },
            candidates: places.map { place in
                pool[place].flatMap { SyntaxModuleEditGen.slotNames.firstIndex(of: $0) } ?? 0
            },
            target: .unfired,
            shared: shared,
            nfd: nfd
        )
    }

    @Test("the vetting refuses keywords, spelled names, modules, platform types and names taken, and only those")
    func vettingRefusesEachHazard() {
        let refused = { (name: String, taken: [String]) in
            SyntaxModuleEditGen.refusal(of: name, modules: ["Alpha", "gamma_kit"], taken: taken)
        }

        #expect(refused("Type", []) == .keyword)
        #expect(refused("Self", []) == .keyword)
        #expect(refused("Int", []) == .spelled)
        #expect(refused("Double", []) == .spelled)
        #expect(refused("Swift", []) == .spelled)
        #expect(refused("Local0", []) == .spelled)
        #expect(refused("Inner12", []) == .spelled)
        #expect(refused("Alias3", []) == .spelled)
        #expect(refused("Localize", []) == nil)
        #expect(refused("Alpha", []) == .module)
        #expect(refused("Foundation", []) == .module)
        #expect(refused("_Concurrency", []) == .module)
        #expect(refused("Data", []) == .platform)
        #expect(refused("View", []) == .platform)
        #expect(refused("XCTestCase", []) == .platform)
        #expect(refused("Node", ["A0", "Node"]) == .taken)
        #expect(refused("Cafe\u{301}", ["Caf\u{E9}"]) == .takenInAnotherForm)
        #expect(refused("Caf\u{E9}", ["Cafe\u{301}"]) == .takenInAnotherForm)
        #expect(refused("Node", ["A0", "Nodes"]) == nil)
        #expect(refused("Ze\u{301}ro", []) == nil)
    }

    @Test("a slot named like a platform type keeps its name, in the pool and in both sub-branches")
    func platformNamedSlotKeepsItsName() {
        let plain = Self.handBuilt(parents: [0: 0, 1: 0, 2: 2, 3: 2], references: [])
        let draft = SyntaxModuleDraft(
            targetCount: plain.targetCount,
            thirdIsTest: plain.thirdIsTest,
            fileCounts: plain.fileCounts,
            nfdFiles: plain.nfdFiles,
            slots: plain.slots,
            references: plain.references,
            locals: plain.locals,
            groups: plain.groups,
            imports: plain.imports,
            twins: plain.twins,
            shadow: SyntaxModuleDraft.Shadow(present: true, module: 0, place: 1, source: 0, form: .stored)
        )
        let fired = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)

        let pooled = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [1: "Node"], shared: .unfired, nfd: .unfired))
        let paired = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [:], shared: fired, nfd: fired))

        #expect(draft.resolved[1]?.name == "Bool")
        #expect(pooled.names.slots.isEmpty)
        let refusal = SyntaxModuleEditGen.slotRefused + SyntaxModuleEditGen.platformNamed
        #expect(pooled.labels == [refusal, SyntaxModuleEditGen.nothingRenamed].sorted())
        #expect(paired.names.slots.keys.contains(1) == false)
        #expect(paired.labels.contains(SyntaxModuleEditGen.sharedRefused + SyntaxModuleEditGen.noPair))
        #expect(paired.labels.contains(SyntaxModuleEditGen.nfdName))
    }

    @Test("a target rename is refused for its own name, another's folder, a module's, a hazard's and a type's")
    func targetVettingRefusesEachHazard() {
        let held = Self.handBuilt(parents: [0: 0], references: []).resolved
        let refused = { (name: String, c99Name: String, place: Int) in
            SyntaxModuleEditGen.targetRefusal((name: name, c99Name: c99Name), at: place, held: held)
        }

        #expect(refused("Omega", "Omega", 0) == nil)
        #expect(refused("delta-core", "delta_core", 2) == nil)
        #expect(refused("alpha", "alpha", 0) == nil)
        #expect(refused("Alpha", "Alpha", 0) == SyntaxModuleEditGen.ownName)
        #expect(refused("beta", "beta", 0) == SyntaxModuleEditGen.otherTarget)
        #expect(refused("alpha", "alpha", 1) == SyntaxModuleEditGen.otherTarget)
        #expect(refused("Gamma-Kit", "Gamma_Kit", 0) == SyntaxModuleEditGen.otherTarget)
        #expect(refused("Foundation", "Foundation", 1) == SyntaxModuleEditGen.Refusal.module.rawValue)
        #expect(refused("Omega", "_Concurrency", 1) == SyntaxModuleEditGen.Refusal.module.rawValue)
        #expect(refused("Type", "Type", 0) == SyntaxModuleEditGen.Refusal.keyword.rawValue)
        #expect(refused("Bool", "Bool", 1) == SyntaxModuleEditGen.Refusal.spelled.rawValue)
        #expect(refused("Local3", "Local3", 2) == SyntaxModuleEditGen.Refusal.spelled.rawValue)
        #expect(refused("Omega", "Int", 0) == SyntaxModuleEditGen.Refusal.spelled.rawValue)
        #expect(refused("Data", "Data", 1) == SyntaxModuleEditGen.Refusal.platform.rawValue)
        #expect(refused("View", "View", 2) == SyntaxModuleEditGen.Refusal.platform.rawValue)
        #expect(refused("A0", "A0", 1) == SyntaxModuleEditGen.typeName)
    }

    @Test("two nested types under two parents take one name, and a pair one inside the other is refused")
    func sharedNameUnderTwoParents() {
        let apart = Self.handBuilt(parents: [0: 0, 1: 0, 2: 2, 3: 2], references: [])
        let within = Self.handBuilt(parents: [0: 0, 1: 0, 2: 1], references: [])
        let fired = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)

        let shared = SyntaxModuleEditGen.rename(apart, Self.draw(pool: [:], shared: fired, nfd: .unfired))
        let refused = SyntaxModuleEditGen.rename(within, Self.draw(pool: [:], shared: fired, nfd: .unfired))

        #expect(shared.names.slots == [1: "Core", 3: "Core"])
        #expect(shared.labels == [SyntaxModuleEditGen.sharedName])
        let text = "\nstruct A0 {\n    struct Core {\n    }\n}\n\nstruct A2 {\n    struct Core {\n    }\n}\n"
        #expect(apart.files(names: shared.names)["Alpha"]?.map(\.source) == [text])
        #expect(refused.names.slots.isEmpty)
        let refusal = SyntaxModuleEditGen.sharedRefused + SyntaxModuleEditGen.noPair
        #expect(refused.labels == [refusal, SyntaxModuleEditGen.nothingRenamed].sorted())
    }

    @Test("a name re-spelled in NFD is spelled in NFC before the edit, and its NFC spelling in the pool is refused")
    func nfdNameIsReSpelled() {
        let draft = Self.handBuilt(parents: [0: 0, 1: 1], references: [])
        let fired = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)

        let edit = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [1: "Caf\u{E9}"], shared: .unfired, nfd: fired))

        #expect(edit.before.slots.mapValues { Array($0.utf8) } == [0: Array("Caf\u{E9}".utf8)])
        #expect(edit.names.slots.mapValues { Array($0.utf8) } == [0: Array("Cafe\u{301}".utf8)])
        let before = draft.files(names: edit.before)["Alpha"]?.first?.source ?? ""
        let after = draft.files(names: edit.names)["Alpha"]?.first?.source ?? ""
        #expect(Array(before.utf8) == Array("\nstruct Caf\u{E9} {\n}\n\nstruct A1 {\n}\n".utf8))
        #expect(Array(after.utf8) == Array("\nstruct Cafe\u{301} {\n}\n\nstruct A1 {\n}\n".utf8))
        let refusedLabel = SyntaxModuleEditGen.slotRefused + SyntaxModuleEditGen.Refusal.takenInAnotherForm.rawValue
        #expect(edit.labels == [refusedLabel, SyntaxModuleEditGen.nfdName].sorted())
    }

    @Test("a rename reorders two cycles of one size when their first members' new names order them the other way")
    func renameReordersEqualCycles() {
        let draft = Self.handBuilt(parents: [0: 0, 1: 1, 2: 2, 3: 3], references: [(0, 1), (1, 0), (2, 3), (3, 2)])
        let first = Self.draw(pool: [0: "Wing", 1: "Zf"], shared: .unfired, nfd: .unfired)
        let second = Self.draw(pool: [2: "Wing", 3: "Zf"], shared: .unfired, nfd: .unfired)

        let swapped = SyntaxModuleEditGen.rename(draft, first)
        let unswapped = SyntaxModuleEditGen.rename(draft, second)

        let kept = [SyntaxModuleDraft.sameSizeCycles, SyntaxModuleEditGen.cycleRenamed, SyntaxModuleEditGen.slotRenamed]
        #expect(swapped.labels == (kept + [SyntaxModuleEditGen.cyclesReordered]).sorted())
        #expect(unswapped.labels == kept.sorted())
    }

    /// Two 2-cycles, {A0, A1.A2} and {A1, A0.A3}, whose first members
    /// order apart in code points and canonically once A0 is re-spelled
    /// `Ze\u{301}ro` (NFC `Z\u{E9}ro` before) and A1 renamed `Zf`: by
    /// scalars `e` comes before `f`, so A0's cycle comes first, as the
    /// product numbers them (`CodePointOrder`); `String`'s `<` compares NFC
    /// `\u{E9}` with `f` and would keep A1's first, as before the rename.
    @Test("a rename reorders two cycles of one size by their first members' scalars, not canonically")
    func renameReordersEqualCyclesByScalars() {
        let draft = Self.handBuilt(parents: [0: 0, 1: 1, 2: 1, 3: 0], references: [(0, 2), (2, 0), (1, 3), (3, 1)])
        let nfd = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 1)

        let edit = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [1: "Zf"], shared: .unfired, nfd: nfd))

        #expect(edit.before.slots.mapValues { Array($0.unicodeScalars) } == [0: Array("Z\u{E9}ro".unicodeScalars)])
        #expect(edit.names.slots.mapValues { Array($0.unicodeScalars) } == [
            0: Array("Ze\u{301}ro".unicodeScalars), 1: Array("Zf".unicodeScalars)
        ])
        #expect(Set(draft.edgeCycles) == [[0, 2], [1, 3]])
        #expect(edit.labels.contains(SyntaxModuleEditGen.cyclesReordered))
    }

    /// Slots 0 (`private`) and 1 in the first file name each other, and
    /// slot 2 in the second names 0, which its file can't see, and is
    /// named by it: SwiftCodeMetrics stores the cycle {0, 1} alone, which
    /// `draftCycles`, leaving out every reference into a `private` family,
    /// misses.
    @Test("a rename's cycle classes read the edge model: a cycle through a private type from its file counts")
    func renameCycleClassesReadTheEdgeModel() {
        let draft = Self.movable(
            files: 2,
            slots: [
                0: Self.top(file: 0, fileScoped: true), 1: Self.top(file: 0, fileScoped: false),
                2: Self.top(file: 1, fileScoped: false)
            ],
            references: [
                Self.ref(1, 0, .stored), Self.ref(0, 1, .stored), Self.ref(2, 0, .stored), Self.ref(0, 2, .stored)
            ]
        )

        let inCycle = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [1: "Wing"], shared: .unfired, nfd: .unfired))
        let outside = SyntaxModuleEditGen.rename(draft, Self.draw(pool: [2: "Wing"], shared: .unfired, nfd: .unfired))

        #expect(draft.draftCycles.isEmpty)
        #expect(draft.edgeCycles == [[0, 1]])
        #expect(inCycle.labels == [SyntaxModuleEditGen.cycleRenamed, SyntaxModuleEditGen.slotRenamed].sorted())
        #expect(outside.labels == [SyntaxModuleEditGen.slotRenamed])
    }
}
