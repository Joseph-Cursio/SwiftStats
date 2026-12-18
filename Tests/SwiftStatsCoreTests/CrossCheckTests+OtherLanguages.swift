//
//  CrossCheckTests+OtherLanguages.swift
//  SwiftStatsCoreTests
//
//  Module values in a package that has a target with no Swift source (M7b,
//  design §2.5, §6.2.2): a known issue.
//

@testable import SwiftStatsCore
import Testing

/// A C target imported by Swift code. The facts' targets are those with
/// Swift sources, the modules SwiftCodeMetrics is given, so its `cePackage`
/// leaves the C target out. M7's module edge to it is a `package` one, since
/// the package declares it, so the index side's `cePackage` counts it. Both
/// sides hold the pair, so no item explains the difference, and the value and
/// the instability that follows from it are unclassified. Design §2.5 counts
/// "scanned modules" and §6.2.2 the module's `package` edges, "with SCM's
/// definitions"; the two differ here, and which holds awaits the owner's
/// ruling. Nothing here expects a count or a kind.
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

    @Test("a module importing a target with no Swift source has no unclassified module value (a known issue)")
    func packageEdgeOutsideTargets() {
        let shim = Self.shimFacts(.package)

        #expect(CrossCheck.make(shim).items.allSatisfy { $0.family == .moduleValues })
        #expect(Self.values(Self.shimFacts(.dependency)).isEmpty)
        withKnownIssue("the index side's `cePackage` counts an edge to a target the syntax side doesn't scan") {
            #expect(Self.values(shim).map(\.kind).contains(.unclassified) == false)
        }
    }
}
