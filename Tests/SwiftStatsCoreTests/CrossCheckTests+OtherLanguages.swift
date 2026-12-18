//
//  CrossCheckTests+OtherLanguages.swift
//  SwiftStatsCoreTests
//
//  Module values in a package that has a target with no Swift source (M7b,
//  design §2.5, §6.2.2, erratum E13).
//

@testable import SwiftStatsCore
import Testing

/// A C target imported by Swift code. The facts' targets are those with
/// Swift sources, the modules SwiftCodeMetrics is given, so its `cePackage`
/// leaves the C target out. M7's module edge to it is a `package` one, since
/// the package declares it. The index side's `cePackage` counts only the
/// `package` edges to a target of the facts, as SwiftCodeMetrics does, so the
/// two agree, and a difference that one-sided pairs do explain is classed.
/// The edge still counts in `ceAll`, on both sides.
extension CrossCheckTests {
    /// A scan's module facts where `Core` imports `CShim`, which is no target
    /// of the facts, and `Ext` imports `Core`; `kind` is the edge's to
    /// `CShim`.
    static func shimFacts(_ kind: IndexModuleEdge.Kind) -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [
            CrossCheckSamples.pair("Core", "CShim", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Ext", "Core", facts: 1, conditional: 0)
        ]
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "CShim", kind: kind, references: nil, files: 1),
            IndexModuleEdge(fromModule: "Ext", toModule: "Core", kind: .package, references: 1, files: 1)
        ]
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 1, cePackage: 0, caDirect: 1, caTests: 0)
        facts.moduleValues["Ext"] = CrossCheckSamples.values(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0)
        return facts
    }

    /// `shimFacts(.package)` with `Core` importing the test target
    /// `CoreTests` too, on both sides. A test target is a target of the
    /// facts, so its edge counts.
    static func testImportFacts() -> CrossCheckFacts {
        var facts = shimFacts(.package)
        facts.syntaxPairs.append(CrossCheckSamples.pair("Core", "CoreTests", facts: 1, conditional: 0))
        facts.moduleEdges.append(
            IndexModuleEdge(fromModule: "Core", toModule: "CoreTests", kind: .package, references: 1, files: 1)
        )
        let imported = facts.moduleEdges.filter { $0.fromModule == "Core" }.count
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: imported, cePackage: 1, caDirect: 1, caTests: 0)
        facts.moduleValues["CoreTests"] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0)
        return facts
    }

    /// Facts where the index alone has `Core`'s edge to `Ext`, which no file
    /// imports, as through a re-export, and `Core` has an edge to `CShim`
    /// too: one a file imports, on both sides, when `isShared`, else one only
    /// the index has. No scan is known to give the second: M7 reads no
    /// definition in a C target, so a re-exported one gets no edge.
    static func reexportedFacts(isShared: Bool) -> CrossCheckFacts {
        let files = isShared ? 1 : 0
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = isShared ? [CrossCheckSamples.pair("Core", "CShim", facts: 1, conditional: 0)] : []
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "CShim", kind: .package, references: 0, files: files),
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 1, files: 0)
        ]
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: files, cePackage: 0, caDirect: 0, caTests: 0)
        return facts
    }

    /// `facts`' module value items, one text each: the value, its kind, its
    /// two sides and the modules whose pairs explain it.
    private static func valueTexts(_ facts: CrossCheckFacts) -> [String] {
        values(facts).map { kind, value in
            let sides = [value.syntax, value.index].map { $0.map { "\($0)" } ?? "none" }.joined(separator: " and ")
            return "\(value.module) \(value.value) \(kind.rawValue): \(sides), by \(value.explainedBy.map(\.toModule))"
        }
    }

    @Test("a module importing a target with no Swift source agrees in every value, whatever the edge's kind")
    func packageEdgeOutsideTargets() {
        let block = CrossCheck.make(Self.shimFacts(.package))

        #expect(block.items.isEmpty)
        // Five values of each of the four targets.
        #expect(block.agreements.first { $0.family == .moduleValues }?.count == 20)
        #expect(block == CrossCheck.make(Self.shimFacts(.dependency)))
    }

    @Test("an edge to a test target counts in cePackage, as one to any target of the facts does")
    func packageEdgeIntoTests() {
        #expect(CrossCheck.make(Self.testImportFacts()).items.isEmpty)
    }

    @Test("a re-exported target explains the whole of cePackage beside an edge to a target with no Swift source")
    func reexportBesideUnscannedTarget() {
        let rest = [
            "Core cePackage reexport: 0.0 and 1.0", "Core instability reexport: none and 1.0",
            "Ext caDirect reexport: 0.0 and 1.0", "Ext instability reexport: none and 0.0"
        ].map { $0 + ", by [\"Ext\"]" }

        #expect(Self.valueTexts(Self.reexportedFacts(isShared: true))
            == ["Core ceAll reexport: 1.0 and 2.0, by [\"Ext\"]"] + rest)
        // An index-only edge to `CShim` feeds `ceAll` and not `cePackage`.
        #expect(Self.valueTexts(Self.reexportedFacts(isShared: false))
            == ["Core ceAll reexport: 0.0 and 2.0, by [\"CShim\", \"Ext\"]"] + rest)
    }

    @Test("the references and models count an edge to a target with no Swift source as the cross-check does")
    func unscannedTargetReferences() {
        let samples = [
            Self.shimFacts(.package), Self.testImportFacts(), Self.reexportedFacts(isShared: true),
            Self.reexportedFacts(isShared: false)
        ]
        for facts in samples {
            let reference = CrossCheckFactsGen.reference(facts)
            let block = CrossCheck.make(facts)

            #expect(CrossCheckPBT.checkModel(reference, block))
            #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: reference), block))
            #expect(CrossCheckShapePBT.fieldFailures(reference, block).isEmpty)
            #expect(CrossCheckShapePBT.summaryFailures(reference, block).isEmpty)
        }
    }
}
