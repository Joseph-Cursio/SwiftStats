//
//  SyntaxMetamorphicPBT+AdditionDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.8's shared check
//  (`checkAddition`; design D15, design-v2 §9): cycle members read by
//  number, each old type keeping the number its cycle had before the
//  addition, where another cycle now stands; `cePackage` counting every
//  package target; and, for the clauses those two leave alone, a block
//  that drops a fresh type, an old edge or a fresh one, joins the fresh
//  cycle to the old, or stores its import pairs, unresolved extensions or
//  warnings backwards. Each defect is a change to a named example's measures
//  giving the planted product's output, and the check must fail on it.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `added` with each type `original` stores numbered as `original`
    /// numbered it, the cycles listed as `added` lists them: the output of
    /// a product that reads a cycle's members by a number it had before
    /// the addition.
    static func readingByOldNumber(
        _ added: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built
    ) -> SyntaxCouplingBuilder.Built {
        let oldNumber = Dictionary(original.report.types.map { (row($0.identity, map: nil), $0.cycle) }) { first, _ in
            first
        }
        let types = added.report.types.map { type in
            var kept = type
            kept.cycle = oldNumber[row(type.identity, map: nil)] ?? type.cycle
            return kept
        }
        return rebuilt(added, types: types, edges: added.report.typeEdges, cycles: added.report.typeCycles)
    }

    /// `built` with each target's `cePackage` the number of the package's
    /// other targets, whether it imports them or not.
    static func countingEveryTarget(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let values = built.moduleValues.mapValues { values in
            SyntaxModuleValues(
                ceAll: values.ceAll,
                cePackage: built.moduleValues.count - 1,
                ceWithReexports: values.ceWithReexports,
                caDirect: values.caDirect,
                caWithReexports: values.caWithReexports,
                caTests: values.caTests,
                instability: values.instability,
                importPairs: values.importPairs
            )
        }
        return SyntaxCouplingBuilder.Built(report: built.report, moduleValues: values, warnings: built.warnings)
    }

    @Test("a planted defect's block fails unrelatedAdditionsChangeNothingOld's law: cycle members read by number")
    func membersByNumberDefectDetected() {
        let edit = Self.largerCycleEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let planted = Self.readingByOldNumber(added, original: original)

        #expect(Self.checkAddition(added, original: original, edit: edit))
        #expect(Self.cycles(planted) == ["1: Fresh0 Fresh1 Fresh2", "2: A0 A1"])
        #expect(Self.cycleNumbers(planted) == ["A0 1", "A1 1", "Fresh0 1", "Fresh1 1", "Fresh2 1"])
        PlantedDefect.expectDetected("cycle members read by number", sourceLocation: #_sourceLocation) {
            Self.checkAddition(planted, original: original, edit: edit)
        }
    }

    @Test("a planted defect's block fails unrelatedAdditionsChangeNothingOld's law: cePackage counts every target")
    func everyTargetCountedDefectDetected() {
        let edit = Self.freshTargetEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (plantedOriginal, planted) = (Self.countingEveryTarget(original), Self.countingEveryTarget(added))

        #expect(Self.checkAddition(added, original: original, edit: edit))
        #expect(plantedOriginal.moduleValues["Alpha"]?.cePackage == 1)
        #expect(planted.moduleValues["Alpha"]?.cePackage == 2)
        PlantedDefect.expectDetected("cePackage counting every package target", sourceLocation: #_sourceLocation) {
            Self.checkAddition(planted, original: plantedOriginal, edit: edit)
        }
    }

    @Test("a planted defect's block fails unrelatedAdditionsChangeNothingOld's law: a type, edge or cycle not as added")
    func droppedOrJoinedDefectsDetected() {
        let edit = Self.largerCycleEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (types, edges, cycles) = (added.report.types, added.report.typeEdges, added.report.typeCycles)
        let joined = SyntaxCouplingReport.TypeCycle(number: 1, members: types.map(\.identity))
        let renumbered = types.map { type in
            var member = type
            member.cycle = 1
            return member
        }
        let planted = [
            "a fresh type not stored": Self.rebuilt(added, types: types.dropLast(), edges: edges, cycles: cycles),
            "an old edge lost": Self.rebuilt(added, types: types, edges: Array(edges.dropFirst()), cycles: cycles),
            "a fresh edge lost": Self.rebuilt(added, types: types, edges: edges.dropLast(), cycles: cycles),
            "the fresh cycle joined to the old": Self.rebuilt(added, types: renumbered, edges: edges, cycles: [joined])
        ]

        #expect(Self.edges(added).map { $0.split(separator: " ")[0] } == [
            "A0>A1", "A1>A0", "Fresh0>Fresh1", "Fresh1>Fresh2", "Fresh2>Fresh0"
        ])
        for (defect, built) in planted.sorted(by: { $0.key < $1.key }) {
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkAddition(built, original: original, edit: edit)
            }
        }
    }

    @Test("a planted defect's block fails unrelatedAdditionsChangeNothingOld's law: a module-level list backwards")
    func additionListOrderDefectsDetected() {
        let edit = Self.freshTargetEdit()
        guard let (original, added) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let listed = Self.listingTwo(original, backwards: nil)

        #expect(Self.checkAddition(Self.listingTwo(added, backwards: nil), original: listed, edit: edit))
        for list in ["import pairs", "unresolved extensions", Self.warningList] {
            PlantedDefect.expectDetected("the \(list) backwards", sourceLocation: #_sourceLocation) {
                Self.checkAddition(Self.listingTwo(added, backwards: list), original: listed, edit: edit)
            }
        }
    }
}
