//
//  SyntaxMetamorphicPBT+MonotoneExamples.swift
//  SwiftStatsCoreTests
//
//  R2.9's named examples (`addingAReferenceOnlyGrows`), each a hand-built
//  draft and addition measured before and after, judged by the property's
//  own check: a reference that closes a path between two cycles joins them;
//  a reference into another target adds an import pair, a line in every
//  file of its source's target, and moves only the two targets' module
//  values; and an import from a file of its own bumps the pair its target
//  has and moves none.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// Each import pair in `built` with its facts and files, in list
    /// order.
    static func pairs(_ built: SyntaxCouplingBuilder.Built) -> [String] {
        built.report.moduleEdges.map { "\($0.fromModule)>\($0.toModule) \($0.facts) in \($0.files)" }
    }

    /// `name`'s module values in `built`: `cePackage`, `importPairs`,
    /// `caDirect`, `caTests`, and its instability's description.
    static func moduleCounts(_ name: String, in built: SyntaxCouplingBuilder.Built) -> String {
        guard let values = built.moduleValues[name] else {
            return "none"
        }
        return "ce \(values.cePackage) pairs \(values.importPairs) ca \(values.caDirect) tests \(values.caTests) "
            + "instability \(values.instability.map { "\($0)" } ?? "nil")"
    }

    /// `addedReferenceJoinsTwoCycles`' addition: in `Alpha`, `A0` and `A1`
    /// name each other, so do `A2` and `A3`, and `A1` names `A2`; a method
    /// of `A2` naming `A0` closes the path back.
    static func joiningEdit() -> SyntaxModuleEdit {
        let size = 2
        let references = [0, size].flatMap { [($0, $0 + 1), ($0 + 1, $0)] } + [(1, size)]
        let parents = Dictionary(uniqueKeysWithValues: (0..<size + size).map { ($0, $0) })
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: parents, references: references)
        let draw = SyntaxModuleEditGenTests.growthDraw(imports: false, closes: true, beside: false, form: .signature)
        return SyntaxModuleEditGen.grow(draft, draw)
    }

    /// A draft of two targets, `Alpha`, of two files, holding `A0`, and
    /// `Beta`, holding `B0`, with `references` between them.
    static func twoTargets(_ references: [SyntaxModuleDraft.Reference]) -> SyntaxModuleDraft {
        let plain = SyntaxModuleEditGenTests.top(file: 0, fileScoped: false)
        let slots = [0: plain, SyntaxModuleDraft.slotsPerTarget: plain]
        let files = 2
        let one = SyntaxModuleEditGenTests.movable(files: files, slots: slots, references: references)
        return SyntaxModuleDraft(
            targetCount: slots.count,
            thirdIsTest: false,
            fileCounts: one.fileCounts,
            nfdFiles: false,
            slots: one.slots,
            references: references,
            locals: [],
            groups: [],
            imports: one.imports,
            twins: [],
            shadow: .absent
        )
    }

    /// `addedCrossTargetReferenceAddsAPair`'s addition: `Alpha`'s `A0`
    /// stores a `B0` of `Beta`, the first name of `Beta` in `Alpha`.
    static func crossTargetEdit() -> SyntaxModuleEdit {
        let draw = SyntaxModuleEditGenTests.growthDraw(imports: false, closes: false, beside: false, form: .stored)
        return SyntaxModuleEditGen.grow(twoTargets([]), draw)
    }

    /// `addedImportBumpsOnePair`'s addition: `Alpha` names `Beta`
    /// already, and gains a file holding `import Beta` alone.
    static func bumpingEdit() -> SyntaxModuleEdit {
        let draft = twoTargets([SyntaxModuleEditGenTests.ref(0, SyntaxModuleDraft.slotsPerTarget, .stored)])
        let draw = SyntaxModuleEditGen.GrowthDraw(
            imports: true,
            ownFile: true,
            closes: false,
            beside: false,
            source: 0,
            target: 0,
            file: 0,
            form: .stored
        )
        return SyntaxModuleEditGen.grow(draft, draw)
    }

    /// The cycles of `A0` and `A1` and of `A2` and `A3` become one of
    /// four; `A2` names one more type, and one more names `A0`.
    @Test("a reference closing a path between two cycles joins them: four members, one number, no count falls")
    func addedReferenceJoinsTwoCycles() {
        let edit = Self.joiningEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let counts = { (built: SyntaxCouplingBuilder.Built) in
            built.report.types.map { "\($0.typePath) \($0.ceTotal) \($0.caWithinModule)" }
        }

        #expect(edit.labels.contains(SyntaxModuleEditGen.joinsCycles))
        #expect(Self.cycles(original) == ["1: A0 A1", "2: A2 A3"])
        #expect(Self.cycles(grown) == ["1: A0 A1 A2 A3"])
        #expect(Self.cycleNumbers(grown) == ["A0 1", "A1 1", "A2 1", "A3 1"])
        #expect(counts(original) == ["A0 1 1", "A1 2 1", "A2 1 2", "A3 1 1"])
        #expect(counts(grown) == ["A0 1 2", "A1 2 1", "A2 2 2", "A3 1 1"])
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
    }

    /// `Alpha` had no pair: both its files now import `Beta`, so the pair
    /// has two facts in two files, `Alpha` imports one module more and
    /// `Beta` gains one importer. No edge crosses a target.
    @Test("a first reference into another target adds one pair, and moves only its ends' ce and ca")
    func addedCrossTargetReferenceAddsAPair() {
        let edit = Self.crossTargetEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }

        #expect(edit.labels.contains(SyntaxModuleEditGen.referenceAddsPair))
        #expect(Self.pairs(original).isEmpty)
        #expect(Self.pairs(grown) == ["Alpha>Beta 2 in 2"])
        for name in ["Alpha", "Beta"] {
            #expect(Self.moduleCounts(name, in: original) == "ce 0 pairs 0 ca 0 tests 0 instability nil")
        }
        #expect(Self.moduleCounts("Alpha", in: grown) == "ce 1 pairs 1 ca 0 tests 0 instability 1.0")
        #expect(Self.moduleCounts("Beta", in: grown) == "ce 0 pairs 0 ca 1 tests 0 instability 0.0")
        #expect(grown.report.typeEdges.isEmpty)
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
    }

    /// The pair's two facts in two files become three in three; a module
    /// imported from one more file is still one module.
    @Test("an import from a file of its own bumps its pair by one fact and one file, and no module value")
    func addedImportBumpsOnePair() {
        let edit = Self.bumpingEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }

        #expect(edit.labels.contains(SyntaxModuleEditGen.importOwnFile))
        #expect(Self.pairs(original) == ["Alpha>Beta 2 in 2"])
        #expect(Self.pairs(grown) == ["Alpha>Beta 3 in 3"])
        #expect(grown.moduleValues == original.moduleValues)
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
    }
}
