//
//  SyntaxMetamorphicPBT+RenameDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.6's shared check
//  (`checkRename`; design D15, design-v2 §9): cycle numbers kept from the
//  old names, and identities ordered by NFC (Swift's `<`) rather than code
//  points. Each defect is a function giving the planted product's output
//  on a named example's measures, and the check must fail on it. The
//  third planted defect, extension facts joined by last path component,
//  needs the product's join and is calibrated in scratch only.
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

    /// `renamed` with its types listed in NFC order of their parts
    /// (Swift's `<`), its edges by their endpoints' places in that list:
    /// the output of a product ordering identities by NFC.
    static func orderedByNFC(_ renamed: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let types = renamed.report.types.sorted { fields($0.identity).lexicographicallyPrecedes(fields($1.identity)) }
        let place = Dictionary(types.enumerated().map { ($0.element.identity, $0.offset) }) { first, _ in first }
        let edges = renamed.report.typeEdges.sorted { lhs, rhs in
            [place[lhs.source] ?? 0, place[lhs.target] ?? 0]
                .lexicographicallyPrecedes([place[rhs.source] ?? 0, place[rhs.target] ?? 0])
        }
        return rebuilt(renamed, types: types, edges: edges, cycles: renamed.report.typeCycles)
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
        // `renameSwapsEqualCycleNumbers`' draft and rename.
        let draft = SyntaxModuleEditGenTests.handBuilt(
            parents: [0: 0, 1: 1, 2: 2, 3: 3],
            references: [(0, 1), (1, 0), (2, 3), (3, 2)]
        )
        let edit = SyntaxModuleEditGen.rename(
            draft,
            SyntaxModuleEditGenTests.draw(pool: [0: "Wing", 1: "Zf"], shared: .unfired, nfd: .unfired)
        )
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
        // `nfdTypeNameKeepsIdentity`'s draft and rename.
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1), (1, 0)])
        let nfd = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 1)
        let edit = SyntaxModuleEditGen.rename(
            draft,
            SyntaxModuleEditGenTests.draw(pool: [1: "Zf"], shared: .unfired, nfd: nfd)
        )
        guard let (original, renamed) = Self.renameMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let map = SyntaxRenameMap(edit)
        let planted = Self.orderedByNFC(renamed)

        #expect(Self.checkRename(renamed, original: original, map: map))
        #expect(Self.paths(planted) == [SyntaxRenameMap.key("Zf"), SyntaxRenameMap.key("Ze\u{301}ro")])
        PlantedDefect.expectDetected("identities ordered by NFC", sourceLocation: #_sourceLocation) {
            Self.checkRename(planted, original: original, map: map)
        }
    }
}
