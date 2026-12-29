//
//  SyntaxCouplingBuilderPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  The law of `SyntaxCouplingBuilderPBT` (M7b, design §2.4, §3.6, §3.7 and
//  erratum E15), stated once: a block's types, edges, cycles and warnings
//  are `BuilderJoinModel`'s, list by list. The block is read into the
//  model's own values, every field of an edge among them; a type's other
//  values are SwiftCodeMetrics', and other suites have them.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingBuilderPBT {
    /// `report`'s types, as the model has them.
    static func types(_ report: SyntaxCouplingReport) -> [BuilderJoinModel.StoredType] {
        report.types.map { type in
            BuilderJoinModel.StoredType(
                identity: type.identity,
                file: type.file,
                line: type.line,
                cycle: type.cycle
            )
        }
    }

    /// `report`'s edges, as the model has them; a count of conditional
    /// references left out reads as -1.
    static func edges(_ report: SyntaxCouplingReport) -> [BuilderJoinModel.StoredEdge] {
        report.typeEdges.map { edge in
            BuilderJoinModel.StoredEdge(
                source: edge.source,
                target: edge.target,
                kinds: edge.kinds.map(\.rawValue),
                targetClass: edge.targetClass?.rawValue,
                weakOrUnowned: edge.weakOrUnowned,
                references: edge.references,
                aliasOnly: edge.aliasOnly,
                conditionalReferences: edge.conditionalReferences ?? -1,
                file: edge.file,
                line: edge.line
            )
        }
    }

    /// `report`'s cycles, as the model has them.
    static func cycles(_ report: SyntaxCouplingReport) -> [BuilderJoinModel.StoredCycle] {
        report.typeCycles.map { BuilderJoinModel.StoredCycle(number: $0.number, members: $0.members) }
    }

    /// What is wrong with `built` by `model`, a sentence for each list that
    /// differs.
    static func faults(of built: SyntaxCouplingBuilder.Built, against model: BuilderJoinModel) -> [String] {
        [
            fault("types", types(built.report), model.types),
            fault("edges", edges(built.report), model.edges),
            fault("cycles", cycles(built.report), model.cycles),
            fault("warnings", built.warnings, model.warnings)
        ].compactMap(\.self)
    }

    /// Whether `built`'s types, edges, cycles and warnings are `model`'s, in
    /// order. Records an issue for each list that differs.
    static func check(_ built: SyntaxCouplingBuilder.Built, against model: BuilderJoinModel) -> Bool {
        let faults = faults(of: built, against: model)
        for fault in faults {
            Issue.record(Comment(rawValue: fault))
        }
        return faults.isEmpty
    }

    /// Where the lists `stored` and `expected` first differ, or nil.
    private static func fault<Item: Equatable>(_ name: String, _ stored: [Item], _ expected: [Item]) -> String? {
        guard stored != expected else {
            return nil
        }
        let place = zip(stored, expected).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? min(stored.count, expected.count)
        let item = { (list: [Item]) in
            list.indices.contains(place) ? "\(list[place])" : "nothing"
        }
        return "\(stored.count) \(name) stored and \(expected.count) expected; at \(place), "
            + "\(item(stored)) and not \(item(expected))"
    }
}
