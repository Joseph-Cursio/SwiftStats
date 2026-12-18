//
//  CrossCheckFactsGen+Values.swift
//  SwiftStatsCoreTests
//
//  The module values `CrossCheckFactsGen` gives each target (M7b, design
//  §6.2.2, §6.3.1): `ceAll`, `cePackage`, `caDirect` and `caTests` as its
//  syntax pairs count them, each sometimes one more. Pairs on one side then
//  leave one of the difference unexplained, so the value is unclassified,
//  unless an index-only pair makes the two sides equal again. Instability
//  follows from the values given.
//
//  A value that is one more is synthetic. SwiftCodeMetrics counts a module's
//  values from the imports SwiftStats reads its pairs from, and every target
//  it is given is a package module to the index, so no scan is known to give
//  a value more than its pairs explain.
//
//  The other way round, the index can have a `package` edge to a target that
//  has no Swift source, which neither the facts nor SwiftCodeMetrics list. It
//  is drawn (`unscannedTarget`), and neither side's `cePackage` counts it
//  (design erratum E13). A label counts every such edge: were one counted, its
//  module's `cePackage` would be one more. A `cePackage` that one-sided pairs
//  explain beside such an edge comes too seldom for a label (13 of 1,000
//  draws); `CrossCheckTests.reexportBesideUnscannedTarget` has it.
//
//  Two labels count for each value, only where its own draw is one more and
//  the reference leaves its item unclassified: no one-sided pair feeds it;
//  or each that does has a listed kind, and so has a syntax pair that feeds
//  it not, which counted with them would explain the difference.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// A compared module value that is a count.
    enum CountedValue: String, CaseIterable, Sendable {
        /// The distinct modules it imports.
        case ceAll
        /// Those that are the package's targets.
        case cePackage
        /// The production targets importing it.
        case caDirect
        /// The test targets importing it.
        case caTests

        /// The label of an unclassified difference no one-sided pair feeds.
        var unfedLabel: String {
            "a \(rawValue) difference no pair feeds"
        }

        /// The label of an unclassified difference that a pair feeding
        /// another value would explain.
        var unrelatedLabel: String {
            "a \(rawValue) difference beside unrelated pair items"
        }

        /// Whether the module pair `pair`, from and to, feeds `module`'s
        /// value.
        func isFed(by pair: [String], of module: String) -> Bool {
            switch self {
            case .ceAll:
                pair[0] == module
            case .cePackage:
                pair[0] == module && targets.contains { $0.name == pair[1] }
            case .caDirect:
                pair[1] == module && targets.contains { $0.name == pair[0] && $0.isTest == false }
            case .caTests:
                pair[1] == module && targets.contains { $0.name == pair[0] && $0.isTest }
            }
        }
    }

    /// What is added to each target's counts.
    struct ValueDeltas: Sendable, CustomStringConvertible {
        /// How many there are.
        static let count = targets.count * CountedValue.allCases.count

        /// The deltas, target by target, each target's in `CountedValue`'s
        /// order.
        let drawn: [Int]

        /// The counts that are more than their pairs', as an input's
        /// description prints them.
        var description: String {
            let raised = targets.flatMap { target in
                let values = CountedValue.allCases.filter { self[target.name, $0] > 0 }
                return values.map { "\(target.name) \($0.rawValue)" }
            }
            return "values one more: \(raised.joined(separator: ", "))"
        }

        /// What is added to `module`'s `value`.
        subscript(module: String, value: CountedValue) -> Int {
            let target = targets.firstIndex { $0.name == module } ?? 0
            let place = CountedValue.allCases.firstIndex(of: value) ?? 0
            return drawn[target * CountedValue.allCases.count + place]
        }
    }

    /// A target of the package with no Swift source, so not one the facts
    /// list: a C target, as a scan gives it.
    static let unscannedTarget = "CShim"
    /// The label of a `package` edge to it.
    static let unscannedEdge = "a package edge to a target with no Swift source"
    /// Every label of this file.
    static let valueLabels = CountedValue.allCases.flatMap { [$0.unfedLabel, $0.unrelatedLabel] } + [unscannedEdge]
    /// How many times no delta is listed among the deltas: one count in
    /// eight is one more.
    static let noDeltaWeight = 7
    /// What is added to a count, weighted towards nothing.
    static let deltas = Array(repeating: 0, count: noDeltaWeight) + [1]
    /// Every target's drawn deltas.
    static let valueDeltas = Pick.element(of: deltas)
        .array(of: ValueDeltas.count...ValueDeltas.count)
        .map(ValueDeltas.init)

    /// Adds each target's module values to `facts`: the counts its syntax
    /// pairs give, self pairs and implicit modules left out, plus `deltas`.
    static func addValues(_ deltas: ValueDeltas, to facts: inout CrossCheckFacts) {
        let names = Set(targets.map(\.name))
        let compared = facts.syntaxPairs.filter { pair in
            pair.fromModule != pair.toModule && CrossCheck.implicitModules.contains(pair.toModule) == false
        }
        for name in names {
            let out = Set(compared.filter { $0.fromModule == name }.map(\.toModule))
            let incoming = compared.filter { $0.toModule == name && names.contains($0.fromModule) }
            let into = Set(incoming.map(\.fromModule))
            let tests = into.filter { $0 == "CoreTests" }
            facts.moduleValues[name] = CrossCheckSamples.values(
                ceAll: out.count + deltas[name, .ceAll],
                cePackage: out.intersection(names).count + deltas[name, .cePackage],
                caDirect: into.count - tests.count + deltas[name, .caDirect],
                caTests: tests.count + deltas[name, .caTests]
            )
        }
    }

    /// The value labels `drawn` reaches, given the reference's `items`.
    static func valueLabels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        let unexplained = Set(items.filter { $0.family == .moduleValues && $0.kind == .unclassified }.map(\.key))
        let pairs = items.filter { $0.family == .modulePairs }
        var labels: Set<String> = []
        for target in targets {
            for value in CountedValue.allCases where drawn.deltas[target.name, value] > 0 {
                guard unexplained.contains([target.name, value.rawValue]) else {
                    continue
                }
                let feeding = pairs.filter { value.isFed(by: $0.key, of: target.name) }
                if feeding.isEmpty {
                    labels.insert(value.unfedLabel)
                }
                let unrelated = pairs.contains { pair in
                    pair.side == .syntax && pair.kind != .unclassified
                        && value.isFed(by: pair.key, of: target.name) == false
                }
                if unrelated, feeding.allSatisfy({ $0.kind != .unclassified }) {
                    labels.insert(value.unrelatedLabel)
                }
            }
        }
        let scanned = Set(targets.map(\.name))
        if drawn.facts.moduleEdges.contains(where: { $0.kind == .package && scanned.contains($0.toModule) == false }) {
            labels.insert(unscannedEdge)
        }
        return labels
    }
}
