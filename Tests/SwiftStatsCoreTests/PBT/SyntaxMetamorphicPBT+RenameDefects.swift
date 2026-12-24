//
//  SyntaxMetamorphicPBT+RenameDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.6's shared check
//  (`checkRename`; design D15, design-v2 §9), its card's three: extension
//  facts joined to the first type with their holder's last path component,
//  identities ordered by NFC (Swift's `<`) rather than code points, and
//  cycle numbers kept from the old names. The check must fail on each, on
//  a named example's rename. The first two are functions of a measured
//  block, applied to both measures and giving the planted product's output
//  there (checked against it in scratch). The third changes the renamed
//  block alone and has no planted product to check against: a product
//  never sees the old names. `+MoveDefects`, `+AdditionDefects` and
//  `+MonotoneDefects` use the block builders here.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `renamed` with its cycles numbered as `original` numbered them
    /// (each cycle taking the number of the old cycle whose members map to
    /// its own) and listed by those numbers, each type's `cycle` with
    /// them: the output of a product that kept the numbers from the old
    /// names.
    static func keepingOldNumbers(
        _ renamed: SyntaxCouplingBuilder.Built,
        original: SyntaxCouplingBuilder.Built,
        map: SyntaxRenameMap
    ) -> SyntaxCouplingBuilder.Built {
        var oldNumber: [Set<String>: Int] = [:]
        for cycle in original.report.typeCycles {
            oldNumber[Set(cycle.members.map { row($0, map: map) })] = cycle.number
        }
        var renumbered: [Int: Int] = [:]
        for cycle in renamed.report.typeCycles {
            renumbered[cycle.number] = oldNumber[Set(cycle.members.map { row($0, map: nil) })] ?? cycle.number
        }
        let cycles = renamed.report.typeCycles
            .map { SyntaxCouplingReport.TypeCycle(number: renumbered[$0.number] ?? $0.number, members: $0.members) }
            .sorted { $0.number < $1.number }
        let types = renamed.report.types.map { type in
            var kept = type
            kept.cycle = type.cycle.map { renumbered[$0] ?? $0 }
            return kept
        }
        return rebuilt(renamed, types: types, edges: renamed.report.typeEdges, cycles: cycles)
    }

    /// `built` with its types, and its cycles' members and numbers, by
    /// identities compared in NFC (Swift's `<`), its edges as they were:
    /// the output of a product whose identity order is NFC's, which the
    /// edges' own code point order doesn't read.
    static func orderedByNFC(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let precedes = { (lhs: SyntaxTypeIdentity, rhs: SyntaxTypeIdentity) in
            fields(lhs).lexicographicallyPrecedes(fields(rhs))
        }
        let ordered = cycled(built, by: built.report.typeCycles.map(\.members), order: precedes)
        return rebuilt(
            ordered,
            types: ordered.report.types.sorted { precedes($0.identity, $1.identity) },
            edges: ordered.report.typeEdges,
            cycles: ordered.report.typeCycles
        )
    }

    /// `built` with each edge out of a type whose last path component an
    /// earlier type of its target has left with no reference: on
    /// `sharedNestedEdit()`'s measures (and only shown there), the output
    /// of a product joining each extension fact to the first type with its
    /// holder's last path component. There each type named `Core` has one
    /// edge, from its extension's member: the second's reference is
    /// credited to the first, which has no such edge, and is lost.
    static func creditedToFirstNamesake(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let last = { (type: SyntaxTypeIdentity) in type.typePath.split(separator: ".").last }
        let types = built.report.types.map(\.identity)
        let edges = built.report.typeEdges.map { edge in
            let first = types.first { $0.module == edge.source.module && last($0) == last(edge.source) }
            return first == edge.source ? edge : unplaced(edge, references: 0)
        }
        return rebuilt(built, types: built.report.types, edges: edges, cycles: built.report.typeCycles)
    }

    /// `edge` credited with `references` references, none with a
    /// position.
    static func unplaced(_ edge: SyntaxTypeEdge, references: Int) -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: edge.source,
            target: edge.target,
            kinds: edge.kinds,
            targetClass: edge.targetClass,
            weakOrUnowned: edge.weakOrUnowned,
            references: references,
            aliasOnly: edge.aliasOnly,
            conditionalReferences: edge.conditionalReferences,
            file: nil,
            line: nil
        )
    }

    /// `built` with the cycles whose members are `cycles` in place of its
    /// own: members in the order `order`, numbered from 1, largest first,
    /// then by first member, each type's `cycle` its cycle's number.
    static func cycled(
        _ built: SyntaxCouplingBuilder.Built,
        by cycles: [[SyntaxTypeIdentity]],
        order: (SyntaxTypeIdentity, SyntaxTypeIdentity) -> Bool
    ) -> SyntaxCouplingBuilder.Built {
        let listed = cycles.map { $0.sorted(by: order) }.sorted { lhs, rhs in
            guard lhs.count == rhs.count, let left = lhs.first, let right = rhs.first else {
                return lhs.count > rhs.count
            }
            return order(left, right)
        }
        var numberOf: [SyntaxTypeIdentity: Int] = [:]
        for (offset, member) in listed.enumerated().flatMap({ entry in entry.element.map { (entry.offset, $0) } }) {
            numberOf[member] = offset + 1
        }
        let types = built.report.types.map { type in
            var numbered = type
            numbered.cycle = numberOf[type.identity]
            return numbered
        }
        let numbered = listed.enumerated().map { offset, members in
            SyntaxCouplingReport.TypeCycle(number: offset + 1, members: members)
        }
        return rebuilt(built, types: types, edges: built.report.typeEdges, cycles: numbered)
    }

    /// `built` with `types`, `edges` and `cycles` replacing its own.
    static func rebuilt(
        _ built: SyntaxCouplingBuilder.Built,
        types: [SyntaxTypeValues],
        edges: [SyntaxTypeEdge],
        cycles: [SyntaxCouplingReport.TypeCycle]
    ) -> SyntaxCouplingBuilder.Built {
        let report = built.report
        return SyntaxCouplingBuilder.Built(
            report: SyntaxCouplingReport(
                types: types,
                typeEdges: edges,
                typeCycles: cycles,
                moduleEdges: report.moduleEdges,
                unresolvedExtensions: report.unresolvedExtensions,
                crossCheck: report.crossCheck
            ),
            moduleValues: built.moduleValues,
            warnings: built.warnings
        )
    }

    @Test("a planted defect's block fails renamingMapsTheBlock's law: cycle numbers kept from the old names")
    func oldCycleNumbersDefectDetected() {
        let edit = Self.equalCyclesEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let map = SyntaxRenameMap(edit)
        let planted = Self.keepingOldNumbers(renamed, original: original, map: map)

        #expect(Self.checkRename(renamed, original: original, map: map))
        #expect(planted.report.typeCycles.map(\.number) == [1, 2])
        #expect(planted.report.typeCycles.first?.members.map(\.typePath) == ["Wing", "Zf"])
        PlantedDefect.expectDetected("cycle numbers kept from the old names", sourceLocation: #_sourceLocation) {
            Self.checkRename(planted, original: original, map: map)
        }
    }

    @Test("a planted defect's block fails renamingMapsTheBlock's law: identities ordered by NFC")
    func nfcOrderDefectDetected() {
        let edit = Self.nfdNameEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let map = SyntaxRenameMap(edit)
        let (plantedOriginal, planted) = (Self.orderedByNFC(original), Self.orderedByNFC(renamed))

        #expect(Self.checkRename(renamed, original: original, map: map))
        #expect(Self.paths(planted) == [SyntaxRenameMap.key("Zf"), SyntaxRenameMap.key("Ze\u{301}ro")])
        #expect(Self.cycles(planted) == ["1: Zf Ze\u{301}ro"])
        PlantedDefect.expectDetected("identities ordered by NFC", sourceLocation: #_sourceLocation) {
            Self.checkRename(planted, original: plantedOriginal, map: map)
        }
    }

    @Test("a planted defect's block fails renamingMapsTheBlock's law: extension facts joined by last path component")
    func lastComponentDefectDetected() {
        let edit = Self.sharedNestedEdit()
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let map = SyntaxRenameMap(edit)
        let (plantedOriginal, planted) = (Self.creditedToFirstNamesake(original), Self.creditedToFirstNamesake(renamed))

        #expect(Self.checkRename(renamed, original: original, map: map))
        #expect(Self.edges(plantedOriginal) == [#"A0.A1>A2 ["signature"]:1"#, #"A2.A3>A0 ["signature"]:1"#])
        #expect(Self.edges(planted) == [#"A0.Core>A2 ["signature"]:1"#, #"A2.Core>A0 ["signature"]:0"#])
        PlantedDefect.expectDetected("facts joined by last path component", sourceLocation: #_sourceLocation) {
            Self.checkRename(planted, original: plantedOriginal, map: map)
        }
    }
}
