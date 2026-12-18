//
//  CrossCheckFieldsModelRun+Modules.swift
//  SwiftStatsCoreTests
//
//  The fields model's module pairs, module values and test modules: the M7b
//  design's §6.2.1, §6.2.2 and the test targets of §6.2.3, with the fields
//  §6.6 gives them. A pair or an edge between modules is one stored row
//  (§2.5, §7.1), so nothing merges here.
//
//  Two readings. A target with no stored module values has nothing to
//  compare (§2.5: every target has them). And a test target's edges are
//  those with an end in it: they are the ones §6.2.3 leaves out of the
//  edge items, and SwiftCodeMetrics' edges stay in one module, so both
//  ends are its own.
//

/// Module pairs, module values and test modules.
extension CrossCheckFieldsModelRun {
    /// Two modules, the importing one first.
    private struct ModulePair: Hashable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
    }

    /// The modules whose import SwiftCodeMetrics' `ceAll` leaves out.
    private static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]

    /// The stored values that are compared, by name.
    private static func named(_ stored: CrossCheckReference.ModuleValues) -> [(name: String, value: Double?)] {
        [
            ("ceAll", Double(stored.ceAll)),
            ("cePackage", Double(stored.cePackage)),
            ("caDirect", Double(stored.caDirect)),
            ("caTests", Double(stored.caTests)),
            ("instability", stored.instability)
        ]
    }

    /// The item of an index-only pair.
    private static func item(_ edge: CrossCheckReference.ModuleEdge) -> CrossCheckFieldsModel.Item {
        .init(family: "modulePairs", side: "index", fields: [
            "fromModule": .text(edge.sourceModule),
            "toModule": .text(edge.targetModule),
            "edgeKind": .text(edge.isPackage ? "package" : "dependency"),
            "references": .count(edge.references),
            "files": .count(edge.files)
        ])
    }

    /// The item of a syntax-only pair.
    private static func item(_ pair: CrossCheckReference.SyntaxPair) -> CrossCheckFieldsModel.Item {
        .init(family: "modulePairs", side: "syntax", fields: [
            "fromModule": .text(pair.sourceModule),
            "toModule": .text(pair.targetModule),
            "facts": .count(pair.facts),
            "conditionalFacts": .count(pair.conditionalFacts),
            "exportedFacts": .count(pair.exportedFacts),
            "conditions": .texts(pair.conditions),
            "files": .count(pair.files)
        ])
    }

    /// The pairs on one side only (§6.2.1): the syntax side's less those
    /// from a target to itself and those to an implicit module, against
    /// the index's of both kinds.
    func pairItems() -> [CrossCheckFieldsModel.Item] {
        let compared = facts.syntaxPairs.filter { pair in
            pair.sourceModule != pair.targetModule && Self.implicitModules.contains(pair.targetModule) == false
        }
        let onSyntax = Set(compared.map { ModulePair(source: $0.sourceModule, target: $0.targetModule) })
        let onIndex = Set(facts.moduleEdges.map { ModulePair(source: $0.sourceModule, target: $0.targetModule) })
        let indexOnly = facts.moduleEdges.filter { edge in
            onSyntax.contains(ModulePair(source: edge.sourceModule, target: edge.targetModule)) == false
        }
        let syntaxOnly = compared.filter { pair in
            onIndex.contains(ModulePair(source: pair.sourceModule, target: pair.targetModule)) == false
        }
        return indexOnly.map(Self.item) + syntaxOnly.map(Self.item)
    }

    /// The values that differ (§6.2.2), per target.
    func valueItems() -> [CrossCheckFieldsModel.Item] {
        facts.targets.flatMap { target -> [CrossCheckFieldsModel.Item] in
            guard let stored = facts.syntaxValues[target.name] else {
                return []
            }
            return Self.named(stored).compactMap { name, syntax in
                let index = indexValue(name, of: target.name)
                guard syntax?.bitPattern != index?.bitPattern else {
                    return nil
                }
                return .init(family: "moduleValues", side: nil, fields: [
                    "module": .text(target.name),
                    "value": .text(name),
                    "syntax": syntax.map { .number($0) } ?? .null,
                    "index": index.map { .number($0) } ?? .null
                ])
            }
        }
    }

    /// One item per test target with syntax edges, with how many (§6.2.3).
    func testModuleItems() -> [CrossCheckFieldsModel.Item] {
        testTargets.compactMap { target in
            let edges = facts.syntaxEdges.filter { edge in
                edge.source.key.module == target || edge.target.key.module == target
            }
            guard edges.isEmpty == false else {
                return nil
            }
            return .init(family: "testModules", side: "syntax", fields: [
                "module": .text(target),
                "syntaxEdges": .count(edges.count)
            ])
        }
    }

    /// The index's value `name` of `target`, from the module edges by
    /// SwiftCodeMetrics' definitions (§6.2.2), whose `cePackage` is of
    /// scanned targets (erratum E13).
    private func indexValue(_ name: String, of target: String) -> Double? {
        let outgoing = facts.moduleEdges.filter { $0.sourceModule == target }
        let incoming = facts.moduleEdges.filter { $0.isPackage && $0.targetModule == target }
        let importers = Set(incoming.map(\.sourceModule))
        let packageEnds = Set(outgoing.filter(\.isPackage).map(\.targetModule))
        let cePackage = packageEnds.intersection(facts.targets.map(\.name)).count
        let caDirect = importers.subtracting(testTargets).count
        switch name {
        case "ceAll":
            return Double(Set(outgoing.map(\.targetModule)).count)

        case "cePackage":
            return Double(cePackage)

        case "caDirect":
            return Double(caDirect)

        case "caTests":
            return Double(importers.intersection(testTargets).count)

        default:
            let both = caDirect + cePackage
            return both == 0 ? nil : Double(cePackage) / Double(both)
        }
    }
}
