//
//  SyntaxModuleEditGenTests+RenameReorder.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the rename's last
//  step (`SyntaxModuleEditGen+RenameReorder`): on two cycles of one size,
//  the members whose names would swap them are found and one is given its
//  name; nothing is given on a draft whose cycles differ in size, or when
//  the rename so far already swaps them.
//

import Testing

extension SyntaxModuleEditGenTests {
    /// The rename of `draft` taking `pool`'s names, its reordering step
    /// fired with `pick`.
    static func reordering(_ draft: SyntaxModuleDraft, pool: [Int: String], pick: Int) -> SyntaxModuleEdit {
        var draw = Self.draw(pool: pool, shared: .unfired, nfd: .unfired)
        draw.reorder = SyntaxModuleEditGen.Pick(fires: true, pick: pick, name: 0)
        return SyntaxModuleEditGen.rename(draft, draw)
    }

    @Test("the reordering step gives an early name to a member of the later cycle, the pick choosing which")
    func reorderingGivesTheLaterCycleAnEarlyName() {
        // Two cycles of one size in one target, numbered in this order:
        // `A0` with `A1`, `A2` with `A3`.
        let twoCycles = Self.handBuilt(parents: [0: 0, 1: 1, 2: 2, 3: 3], references: [(0, 1), (1, 0), (2, 3), (3, 2)])
        let first = Self.reordering(twoCycles, pool: [:], pick: 0)
        let second = Self.reordering(twoCycles, pool: [:], pick: 1)
        let overridden = Self.reordering(twoCycles, pool: [2: "Box"], pick: 0)

        #expect(first.names.slots == [2: "A"])
        #expect(second.names.slots == [3: "A"])
        #expect(overridden.names.slots == [2: "A"])
        for edit in [first, second, overridden] {
            #expect(edit.labels.contains(SyntaxModuleEditGen.reorderGiven))
            #expect(edit.labels.contains(SyntaxModuleEditGen.cyclesReordered))
        }
    }

    @Test("the reordering step gives nothing without two cycles of one size, or when they're already swapped")
    func reorderingGivesNothingItNeedNot() {
        // Two cycles of one size in one target, numbered in this order:
        // `A0` with `A1`, `A2` with `A3`.
        let twoCycles = Self.handBuilt(parents: [0: 0, 1: 1, 2: 2, 3: 3], references: [(0, 1), (1, 0), (2, 3), (3, 2)])
        let oneCycle = Self.handBuilt(parents: [0: 0, 1: 1, 2: 2], references: [(0, 1), (1, 0), (1, 2)])
        let single = Self.reordering(oneCycle, pool: [:], pick: 0)
        let swapped = Self.reordering(twoCycles, pool: [0: "Wing", 1: "Zf"], pick: 0)

        #expect(single.names.slots.isEmpty)
        #expect(single.labels.contains(SyntaxModuleEditGen.reorderRefused + SyntaxModuleEditGen.noCycles))
        #expect(swapped.names.slots == [0: "Wing", 1: "Zf"])
        #expect(swapped.labels.contains(SyntaxModuleEditGen.reorderGiven) == false)
        #expect(swapped.labels.contains(SyntaxModuleEditGen.cyclesReordered))
    }
}
