//
//  SyntaxMetamorphicPBT+AdditionExamples.swift
//  SwiftStatsCoreTests
//
//  R2.8's named examples (`unrelatedAdditionsChangeNothingOld`), each a
//  hand-built draft and addition measured before and after, judged by the
//  property's own check: a fresh target that nothing imports leaves two
//  targets' types and module values as they were; and a fresh cycle larger
//  than the package's own takes number 1 and shifts the old one's number,
//  and nothing else of it.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `edit`'s draft measured before and after the addition, or nil when
    /// a package couldn't be written.
    static func additionMeasures(
        _ edit: SyntaxModuleEdit
    ) -> (original: SyntaxCouplingBuilder.Built, added: SyntaxCouplingBuilder.Built)? {
        guard let original = measured(edit.draft, names: edit.before),
              let added = measured(edit.edited, names: edit.names) else {
            return nil
        }
        return (original.coupling, added.coupling)
    }

    /// Each cycle in `built` as its number and its members' paths, in list
    /// order.
    static func cycles(_ built: SyntaxCouplingBuilder.Built) -> [String] {
        built.report.typeCycles.map { "\($0.number): \($0.members.map(\.typePath).joined(separator: " "))" }
    }

    /// Each stored type in `built` as its path and its cycle's number, 0
    /// for none, in list order.
    static func cycleNumbers(_ built: SyntaxCouplingBuilder.Built) -> [String] {
        built.report.types.map { "\($0.typePath) \($0.cycle ?? 0)" }
    }

    /// `freshTargetLeavesOldValues`' addition: `Alpha`'s `A0` stores a
    /// `B0` of `Beta`, and a fresh target, `Delta`, holds `Fresh0` and
    /// `Fresh1`, naming each other.
    static func freshTargetEdit() -> SyntaxModuleEdit {
        let plain = SyntaxModuleEditGenTests.top(file: 0, fileScoped: false)
        let width = SyntaxModuleDraft.slotsPerTarget
        let slots = [0: plain, width: plain]
        let draft = SyntaxModuleEditGenTests.targets(
            slots.count,
            thirdIsTest: false,
            slots: slots,
            references: [SyntaxModuleEditGenTests.ref(0, width, .stored)]
        )
        let draw = SyntaxModuleEditGenTests.freshDraw(
            newTarget: true,
            kinds: [.structType, .classType],
            signatures: [false, true],
            closed: true
        )
        return SyntaxModuleEditGen.addFresh(draft, draw)
    }

    /// `freshLargerCycleRenumbersOnly`'s addition: `A0` and `A1` name each
    /// other in `Alpha`, and a fresh file of it holds a cycle of three.
    static func largerCycleEdit() -> SyntaxModuleEdit {
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1), (1, 0)])
        let draw = SyntaxModuleEditGenTests.freshDraw(
            newTarget: false,
            kinds: [.structType, .classType, .protocolType],
            signatures: [true, false, true],
            closed: true
        )
        return SyntaxModuleEditGen.addFresh(draft, draw)
    }

    /// `Alpha` imports `Beta`, so its `cePackage` is 1 and its instability
    /// 1, and `Beta`'s `caDirect` is 1 and its instability 0. `Delta`,
    /// which imports nothing and which nothing imports, leaves them so,
    /// and adds its own two types alone.
    @Test("a fresh target that nothing imports leaves the old targets' types, pairs and module values as they were")
    func freshTargetLeavesOldValues() {
        let edit = Self.freshTargetEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let pairs = { (built: SyntaxCouplingBuilder.Built) in
            built.report.moduleEdges.map { "\($0.fromModule)>\($0.toModule)" }
        }

        #expect(edit.labels == [SyntaxModuleEditGen.freshCycle, SyntaxModuleEditGen.freshTarget])
        #expect(original.moduleValues.keys.sorted() == ["Alpha", "Beta"])
        #expect(added.moduleValues.keys.sorted() == ["Alpha", "Beta", "Delta"])
        for built in [original, added] {
            #expect(built.moduleValues["Alpha"]?.cePackage == 1)
            #expect(built.moduleValues["Alpha"]?.instability == 1)
            #expect(built.moduleValues["Beta"]?.caDirect == 1)
            #expect(built.moduleValues["Beta"]?.instability == 0)
            #expect(pairs(built) == ["Alpha>Beta"])
        }
        #expect(Self.cycleNumbers(original) == ["A0 0", "B0 0"])
        #expect(Self.cycleNumbers(added) == ["A0 0", "B0 0", "Fresh0 1", "Fresh1 1"])
        #expect(Self.checkAddition(added, original: original, edit: edit))
    }

    /// The cycle of `A0` and `A1` is number 1; the fresh cycle of three is
    /// larger, so it takes number 1 and the old one becomes number 2 with
    /// the same members, and its types' `cycle` with it.
    @Test("a larger fresh cycle takes the first number: the old cycle's number shifts, its members and types keep it")
    func freshLargerCycleRenumbersOnly() {
        let edit = Self.largerCycleEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }

        #expect(edit.labels.contains(SyntaxModuleEditGen.freshRenumbers))
        #expect(Self.cycles(original) == ["1: A0 A1"])
        #expect(Self.cycles(added) == ["1: Fresh0 Fresh1 Fresh2", "2: A0 A1"])
        #expect(Self.cycleNumbers(original) == ["A0 1", "A1 1"])
        #expect(Self.cycleNumbers(added) == ["A0 2", "A1 2", "Fresh0 1", "Fresh1 1", "Fresh2 1"])
        #expect(Self.checkAddition(added, original: original, edit: edit))
    }
}
