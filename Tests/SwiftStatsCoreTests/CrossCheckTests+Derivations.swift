//
//  CrossCheckTests+Derivations.swift
//  SwiftStatsCoreTests
//
//  The cross-check's derivations across families on hand-built facts
//  (M7b, design §6.3.1, §9.2 "derivations": O3, C1).
//

@testable import SwiftStatsCore
import Testing

/// §6.3.1's derivations (M7b design): a module value is classed only when
/// the one-sided pairs feeding it explain the whole difference, with the
/// first of their kinds listed in `explainedBy`, and is `unclassified`
/// when they explain part of it, when one of them is unclassified or when
/// none feeds it; instability follows its `cePackage` and `caDirect`. A
/// cycle inside a larger one on the other side is explained through the
/// union of its overlap group by an index-only edge whose target lies
/// outside the smaller cycle (C1), and is unclassified when that edge is,
/// though another edge inside the union is classed (condition 2), or when
/// the index cycle's members aren't reproduced by its edges (condition 3).
extension CrossCheckTests {
    /// Facts where `Core` imports `Ext` on both sides and `Foundation` and
    /// `Darwin` on the syntax side only, both system modules; `Core`'s
    /// syntax `ceAll` is `ceAll`.
    static func importFacts(ceAll: Int) -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [
            CrossCheckSamples.pair("Core", "Ext", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Core", "Foundation", facts: 1, conditional: 0),
            CrossCheckSamples.pair("Core", "Darwin", facts: 1, conditional: 1)
        ]
        facts.systemModules = [
            IndexSystemModule(module: "Core", systemModule: "Darwin"),
            IndexSystemModule(module: "Core", systemModule: "Foundation")
        ]
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: nil, files: 1)
        ]
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: ceAll, cePackage: 1, caDirect: 0, caTests: 0)
        facts.moduleValues["Ext"] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0)
        return facts
    }

    /// The module value items of `facts`' cross-check.
    static func values(_ facts: CrossCheckFacts) -> [(kind: CrossCheckKind, value: CrossCheckItem.ModuleValue)] {
        CrossCheck.make(facts).items.compactMap { item in
            guard case .moduleValue(let value) = item.detail else {
                return nil
            }
            return (item.kind, value)
        }
    }

    /// Facts where `Alpha`, `Beta` and `Gamma` of `Core` are on both sides,
    /// the syntax side holding the cycle `Alpha ↔ Beta` and the index the
    /// cycle `Alpha → Beta → Gamma → Alpha`, its edge `Beta → Gamma` only
    /// in the index, with `mask`.
    static func nestedCycleFacts(_ mask: TypeEdgeMask) -> CrossCheckFacts {
        let alpha = CrossCheckSamples.nominal("Core", "Alpha")
        let beta = CrossCheckSamples.nominal("Core", "Beta")
        let gamma = CrossCheckSamples.nominal("Core", "Gamma")
        var facts = CrossCheckSamples.facts()
        for identity in [alpha, beta, gamma] {
            facts.addSyntax(identity)
            facts.addIndex(identity, cycle: 1)
        }
        facts.addBothEdge(alpha, beta)
        facts.addBothEdge(beta, alpha)
        facts.addBothEdge(gamma, alpha)
        facts.typeEdges.append(CrossCheckSamples.row(beta, gamma, mask: mask))
        facts.syntaxCycles = [[alpha, beta]]
        return facts
    }

    /// The cycle items of `facts`' cross-check: side, kind, members and
    /// overlapping cycles, each by type path.
    static func cycles(_ facts: CrossCheckFacts) -> [String] {
        CrossCheck.make(facts).items.compactMap { item in
            guard case let .cycle(cycle, side) = item.detail else {
                return nil
            }
            let members = cycle.members.map(\.typePath).joined(separator: ",")
            let overlapping = cycle.overlapping.map { $0.map(\.typePath).joined(separator: ",") }
            return "\(side.rawValue) \(item.kind.rawValue) \(members) overlapping \(overlapping)"
        }
    }

    @Test("a module value the one-sided pairs explain in full takes their first kind and lists them")
    func valueExplained() throws {
        let found = Self.values(Self.importFacts(ceAll: 3))
        let item = try #require(found.first)

        #expect(found.count == 1)
        #expect(item.kind == .systemModule)
        #expect(item.value.module == "Core" && item.value.value == "ceAll")
        #expect(item.value.syntax == 3 && item.value.index == 1)
        #expect(item.value.explainedBy == [
            CrossCheckExplanation(fromModule: "Core", toModule: "Darwin", side: .syntax),
            CrossCheckExplanation(fromModule: "Core", toModule: "Foundation", side: .syntax)
        ])
    }

    @Test("a module value the pairs explain only in part, or none feeds, is unclassified with no explanation")
    func valueInPart() {
        var facts = Self.importFacts(ceAll: 4)
        facts.moduleValues["Ext"] = CrossCheckSamples.values(ceAll: 2, cePackage: 0, caDirect: 1, caTests: 0)
        let found = Self.values(facts)

        #expect(found.map(\.kind) == [.unclassified, .unclassified])
        #expect(found.map { "\($0.value.module) \($0.value.value)" } == ["Core ceAll", "Ext ceAll"])
        let explanations = found.map(\.value.explainedBy)
        #expect(explanations == [[], []])
    }

    @Test("a module value one of whose feeding pairs is unclassified is unclassified, though the count matches")
    func valueFedByUnclassified() {
        var facts = Self.importFacts(ceAll: 4)
        facts.syntaxPairs.append(CrossCheckSamples.pair("Core", "Mystery", facts: 1, conditional: 0))

        #expect(Self.values(facts).map(\.kind) == [.unclassified])
    }

    @Test("instability is classed when its cePackage and caDirect are each equal or classed, with their pairs")
    func instabilityFollows() {
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: nil, files: 0)
        ]
        let found = Self.values(facts)
        let reexport = [CrossCheckExplanation(fromModule: "Core", toModule: "Ext", side: .index)]

        #expect(found.map { "\($0.value.module) \($0.value.value) \($0.kind.rawValue)" } == [
            "Core ceAll reexport", "Core cePackage reexport", "Core instability reexport",
            "Ext caDirect reexport", "Ext instability reexport"
        ])
        #expect(found.allSatisfy { $0.value.explainedBy == reexport })
        #expect(found.map(\.value.syntax) == [0, 0, nil, 0, nil])
        #expect(found.map(\.value.index) == [1, 1, 1, 1, 0])
    }

    @Test("an instability is compared by its bits: -0, which no scan stores, isn't the index side's 0 (§6.2.2)")
    func instabilityBits() {
        let stored = [-0.0, 0.0].map { instability in
            var facts = CrossCheckSamples.facts()
            facts.moduleEdges = [
                IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 1, files: 1)
            ]
            facts.syntaxPairs = [CrossCheckSamples.pair("Core", "Ext", facts: 1, conditional: 0)]
            facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0)
            facts.moduleValues["Ext"] = SyntaxModuleValues(
                ceAll: 0,
                cePackage: 0,
                ceWithReexports: 0,
                caDirect: 1,
                caWithReexports: 1,
                caTests: 0,
                instability: instability,
                importPairs: 0
            )
            return Self.values(facts).map { "\($0.value.module) \($0.value.value) \($0.kind.rawValue)" }
        }

        #expect(stored == [["Ext instability unclassified"], []])
    }

    @Test("a cycle inside a larger one is explained through its group's union by the index-only edge leaving it (C1)")
    func nestedCycleExplained() {
        let facts = Self.nestedCycleFacts([.edge, .sameTarget, .ownerTarget, .implicit])

        #expect(Self.cycles(facts) == [
            "index implicitOnly Alpha,Beta,Gamma overlapping [\"Alpha,Beta\"]",
            "syntax implicitOnly Alpha,Beta overlapping [\"Alpha,Beta,Gamma\"]"
        ])
        #expect(CrossCheck.make(facts).agreements.last == CrossCheckReport.Agreement(family: .cycles, count: 0))
    }

    @Test("a cycle whose explaining edge is unclassified is unclassified, on both sides, beside a classed edge")
    func nestedCycleUnclassified() {
        let facts = Self.nestedCycleFacts(CrossCheckSamples.plainMention)
        var beside = facts
        beside.typeEdges.append(CrossCheckSamples.row(
            CrossCheckSamples.nominal("Core", "Alpha"),
            CrossCheckSamples.nominal("Core", "Gamma"),
            mask: [.edge, .sameTarget, .ownerTarget, .implicit]
        ))
        let expected = [
            "index unclassified Alpha,Beta,Gamma overlapping [\"Alpha,Beta\"]",
            "syntax unclassified Alpha,Beta overlapping [\"Alpha,Beta,Gamma\"]"
        ]

        #expect(Self.cycles(facts) == expected)
        #expect(Self.cycles(beside) == expected)
        #expect(Self.listings(beside, in: .edges).map(\.kind) == ["implicitOnly", "unclassified"])
    }

    @Test("an index cycle its edges don't reproduce is unclassified, though a classed edge lies inside its group")
    func cycleNotReproduced() {
        let beta = CrossCheckSamples.nominal("Core", "Beta")
        let gamma = CrossCheckSamples.nominal("Core", "Gamma")
        let implicit: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, .implicit]
        var facts = Self.nestedCycleFacts(implicit)
        facts.typeEdges[facts.typeEdges.count - 1] = CrossCheckSamples.row(gamma, beta, mask: implicit)
        var reproduced = facts
        reproduced.typeEdges.append(CrossCheckSamples.row(beta, gamma, mask: implicit))

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .implicitOnly, gamma, beta)])
        #expect(Self.cycles(facts) == [
            "index unclassified Alpha,Beta,Gamma overlapping [\"Alpha,Beta\"]",
            "syntax unclassified Alpha,Beta overlapping [\"Alpha,Beta,Gamma\"]"
        ])
        #expect(Self.cycles(reproduced) == [
            "index implicitOnly Alpha,Beta,Gamma overlapping [\"Alpha,Beta\"]",
            "syntax implicitOnly Alpha,Beta overlapping [\"Alpha,Beta,Gamma\"]"
        ])
    }

    @Test("equal cycles on the two sides agree and list no item")
    func equalCyclesAgree() {
        var facts = Self.nestedCycleFacts([.edge, .sameTarget, .ownerTarget, .implicit])
        facts.syntaxEdges.append(CrossCheckSamples.edge(
            CrossCheckSamples.nominal("Core", "Beta"),
            CrossCheckSamples.nominal("Core", "Gamma")
        ))
        facts.typeEdges[facts.typeEdges.count - 1] = CrossCheckSamples.row(
            CrossCheckSamples.nominal("Core", "Beta"),
            CrossCheckSamples.nominal("Core", "Gamma"),
            mask: CrossCheckSamples.plainMention
        )
        facts.syntaxCycles = [
            ["Alpha", "Beta", "Gamma"].map { CrossCheckSamples.nominal("Core", $0) }
        ]
        let block = CrossCheck.make(facts)

        #expect(block.items.isEmpty)
        #expect(block.agreements.map(\.count) == [0, 20, 4, 4, 1])
    }
}
