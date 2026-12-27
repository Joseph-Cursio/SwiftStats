//
//  CrossCheckWorld+Graph.swift
//  SwiftStatsCoreTests
//
//  The edges and cycles of a `CrossCheckWorld`. Cycles are strongly
//  connected components of two or more members, found from what each member
//  reaches rather than by Tarjan's algorithm, which the product uses.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// An edge between two nodes, each named by a text.
    struct Arrow: Hashable, Sendable {
        /// Its source.
        let source: String
        /// Its target.
        let target: String
    }

    /// The test targets' names.
    var testTargets: Set<String> {
        Set(targets.filter(\.isTest).map(\.name))
    }

    /// The syntax edges compared, by label: those of no test target.
    var syntaxArrows: Set<Arrow> {
        let tests = testTargets
        return Set(
            syntaxEdges
                .filter { tests.contains($0.source.module) == false && tests.contains($0.target.module) == false }
                .map { Arrow(source: label(of: $0.source), target: label(of: $0.target)) }
        )
    }

    /// M7's edges, by label.
    var indexArrows: Set<Arrow> {
        let labels = labelsByUSR
        return Set(
            indexLinks.filter { $0.mask.contains(.edge) }.compactMap { row in
                guard let source = row.source.flatMap({ labels[$0] }), let target = labels[row.target] else {
                    return nil
                }
                return Arrow(source: source, target: target)
            }
        )
    }

    /// Each USR's label.
    var labelsByUSR: [String: String] {
        Dictionary(uniqueKeysWithValues: indexNodes.map { ($0.usr, $0.label) })
    }

    /// The syntax cycles as SwiftCodeMetrics finds them, between full
    /// identities, and those stored beside them; each in identity order.
    var syntaxCycles: [[SyntaxTypeIdentity]] {
        let pairs = syntaxTypes.map { (Self.name($0.identity), $0.identity) }
        let names = Dictionary(pairs) { first, _ in first }
        let arrows = syntaxEdges.map { Arrow(source: Self.name($0.source), target: Self.name($0.target)) }
        let found = Self.cycles(Set(arrows)).map { $0.sorted().compactMap { names[$0] } }
        return (found + looseCycles).sorted { first, second in
            (second.count, first.map(Self.name)[0]) < (first.count, second.map(Self.name)[0])
        }
    }

    /// M7's cycles, between USRs, the largest first.
    var indexCycles: [[String]] {
        let arrows = indexLinks.filter { $0.mask.contains(.edge) }.compactMap { row in
            row.source.map { Arrow(source: $0, target: row.target) }
        }
        let found = Self.cycles(Set(arrows)).map { $0.sorted() }
        return found.sorted { ($1.count, $0[0]) < ($0.count, $1[0]) }
    }

    /// A text of its own for the full identity `identity`.
    private static func name(_ identity: SyntaxTypeIdentity) -> String {
        label(identity) + "|" + identity.localTo
    }

    /// The components of two or more members that `arrows` connect both
    /// ways.
    static func cycles(_ arrows: Set<Arrow>) -> Set<Set<String>> {
        let nexts = nexts(arrows)
        let reached = Dictionary(uniqueKeysWithValues: nexts.keys.map { ($0, reach($0, over: nexts)) })
        let components = reached.filter { $0.value.contains($0.key) }.map { node, others in
            others.filter { reached[$0]?.contains(node) == true }
        }
        return Set(components.filter { $0.count > 1 })
    }

    /// What `start` reaches over one or more of `arrows`.
    static func reach(_ start: String, _ arrows: Set<Arrow>) -> Set<String> {
        reach(start, over: nexts(arrows))
    }

    /// The targets of the arrows that leave each node with one.
    private static func nexts(_ arrows: Set<Arrow>) -> [String: [String]] {
        Dictionary(grouping: arrows, by: \.source).mapValues { $0.map(\.target) }
    }

    /// What `start` reaches in one or more steps of `nexts`.
    private static func reach(_ start: String, over nexts: [String: [String]]) -> Set<String> {
        var reached: Set<String> = []
        var waiting = nexts[start] ?? []
        while let node = waiting.popLast() {
            if reached.insert(node).inserted {
                waiting += nexts[node] ?? []
            }
        }
        return reached
    }
}
