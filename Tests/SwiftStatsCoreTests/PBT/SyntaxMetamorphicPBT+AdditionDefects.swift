//
//  SyntaxMetamorphicPBT+AdditionDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.8's shared check
//  (`checkAddition`; design D15, design-v2 §9). Its card's two, cycle
//  members read by number, from the list before it was ordered, and
//  `cePackage` counting every package target, are each a function of a
//  measured block, applied to both measures of a named example's addition
//  and giving the planted product's output there (checked against it in
//  scratch). For the clauses those two leave alone, blocks changed by
//  hand: one that drops a fresh type, an old edge or a fresh one, joins the
//  fresh cycle to the old, or stores its import pairs, unresolved
//  extensions or warnings backwards. The check must fail on each.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `built` with each type's `cycle` its cycle's place among the
    /// cycles by first member, the cycles listed as they were: on
    /// `largerCycleEdit()`'s measures (and only shown there), the output of
    /// a product reading each number's members from the list before it is
    /// ordered, largest first, which there is by first member.
    static func readingByNumber(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let unordered = built.report.typeCycles.map(\.members).sorted { lhs, rhs in
            guard let left = lhs.first, let right = rhs.first else {
                return false
            }
            return identityPrecedes(left, right)
        }
        let types = built.report.types.map { type in
            var read = type
            read.cycle = unordered.firstIndex { $0.contains(type.identity) }.map { $0 + 1 }
            return read
        }
        return rebuilt(built, types: types, edges: built.report.typeEdges, cycles: built.report.typeCycles)
    }

    /// `values` with `cePackage` and `importPairs` in place of its own.
    static func moduleValues(_ values: SyntaxModuleValues, cePackage: Int, importPairs: Int) -> SyntaxModuleValues {
        SyntaxModuleValues(
            ceAll: values.ceAll,
            cePackage: cePackage,
            ceWithReexports: values.ceWithReexports,
            caDirect: values.caDirect,
            caWithReexports: values.caWithReexports,
            caTests: values.caTests,
            instability: values.instability,
            importPairs: importPairs
        )
    }

    /// `built` with each target's `cePackage` the number of the package's
    /// other targets, whether it imports them or not: the output of a
    /// product whose `cePackage` counts every package target.
    static func countingEveryTarget(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let values = built.moduleValues.mapValues { values in
            moduleValues(values, cePackage: built.moduleValues.count - 1, importPairs: values.importPairs)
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
        let (plantedOriginal, planted) = (Self.readingByNumber(original), Self.readingByNumber(added))

        #expect(Self.checkAddition(added, original: original, edit: edit))
        #expect(Self.cycles(planted) == ["1: Fresh0 Fresh1 Fresh2", "2: A0 A1"])
        #expect(Self.cycleNumbers(planted) == ["A0 1", "A1 1", "Fresh0 2", "Fresh1 2", "Fresh2 2"])
        PlantedDefect.expectDetected("cycle members read by number", sourceLocation: #_sourceLocation) {
            Self.checkAddition(planted, original: plantedOriginal, edit: edit)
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
