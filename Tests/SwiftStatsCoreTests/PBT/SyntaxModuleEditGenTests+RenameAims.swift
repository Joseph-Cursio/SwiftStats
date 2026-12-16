//
//  SyntaxModuleEditGenTests+RenameAims.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the drafts a rename is
//  made on (`SyntaxModuleEditGen+RenameAims`): aimed at two cycles of one
//  size, the first draft holding two is taken, and the first draft when
//  none does; aimed at a shared pair, the first draft holding one is
//  taken, with an extension member added to each of the pair whose
//  extension the block wouldn't show, naming a type it gives an edge to.
//

import Testing

extension SyntaxModuleEditGenTests {
    @Test("a draft aimed at two cycles of one size is the first holding two, else the first as drawn")
    func aimedDraftHoldsTwoCyclesOfOneSize() {
        let plain = Self.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1)])
        let cycles = Self.handBuilt(parents: [0: 0, 1: 1, 2: 2, 3: 3], references: [(0, 1), (1, 0), (2, 3), (3, 2)])

        let found = SyntaxModuleEditGen.aimed(plain, [plain, cycles, plain], aim: .sameSizeCycles)
        let missed = SyntaxModuleEditGen.aimed(plain, [plain], aim: .sameSizeCycles)
        let unaimed = SyntaxModuleEditGen.aimed(plain, [cycles], aim: .asDrawn)

        #expect(found.draft.testDescription == cycles.testDescription)
        #expect(found.labels == [SyntaxModuleEditGen.aimedCycles])
        #expect(missed.draft.testDescription == plain.testDescription)
        #expect(missed.labels == [SyntaxModuleEditGen.aimMissed])
        #expect(unaimed.draft.testDescription == plain.testDescription)
        #expect(unaimed.labels.isEmpty)
    }

    @Test("a draft aimed at a shared pair gets an edge-giving extension member on each of the pair that lacks one")
    func aimedDraftGivesThePairExtensionMembers() {
        let plain = Self.handBuilt(parents: [0: 0, 1: 1], references: [])
        let pair = Self.handBuilt(parents: [0: 0, 1: 0, 2: 2, 3: 2], references: [])
        let shown = Self.movable(
            files: 1,
            slots: [
                0: Self.top(file: 0, fileScoped: false), 1: Self.nested(under: 0, inExtension: false),
                2: Self.top(file: 0, fileScoped: false), 3: Self.nested(under: 2, inExtension: false)
            ],
            references: [Self.ref(1, 2, .extensionMember)]
        )

        let added = SyntaxModuleEditGen.aimed(plain, [pair], aim: .sharedPair)
        let partly = SyntaxModuleEditGen.aimed(shown, [], aim: .sharedPair)

        let members = { (draft: SyntaxModuleDraft) in
            draft.references.map { "\($0.source)>\($0.target) \($0.form)" }
        }
        #expect(members(added.draft) == ["1>2 extensionMember", "3>0 extensionMember"])
        #expect(added.labels == [SyntaxModuleEditGen.aimedPair, SyntaxModuleEditGen.memberAdded])
        #expect(members(partly.draft) == ["1>2 extensionMember", "3>0 extensionMember"])
        let held = added.draft.resolved
        let edges = added.draft.edgeReferences.map(\.reference)
        #expect([1, 3].allSatisfy { SyntaxModuleEditGen.showsExtension($0, held: held, edges: edges) })
    }
}
