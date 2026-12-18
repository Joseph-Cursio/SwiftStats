//
//  CrossCheckFieldsModelTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `CrossCheckFieldsModel` (M7b PBT round 2, design
//  §4.1: a reference agrees with the fixture and with hand-worked inputs
//  before it judges the product): the Coupling fixture's T1 block, item
//  for item, and small facts whose every item is worked out by hand from
//  the M7b design's §6.2 and §6.6. Here are the fixture, the module pairs
//  and values, the test modules and the index edges; syntax edges and
//  referrers are in `CrossCheckFieldsMergeTests`, cycles and endpoints in
//  `CrossCheckFieldsCycleTests`.
//

@testable import SwiftStatsCore
import Testing

/// The fields model agrees with the fixture and with hand-worked facts
/// (design D12: a reference has examples of its own).
@Suite("Cross-check fields model")
struct CrossCheckFieldsModelTests {
    private typealias Facts = CrossCheckReference.Facts
    private typealias Mask = CrossCheckReference.Mask
    private typealias Model = CrossCheckFieldsModel
    private typealias Samples = CrossCheckFieldsSamples

    /// A module value's item: its target, its name and its two numbers.
    private struct ValueRow {
        /// The target.
        let module: String
        /// The value's name.
        let name: String
        /// The stored number.
        let syntax: Double?
        /// The index's.
        let index: Double?

        /// The item.
        var item: Model.Item {
            .init(family: "moduleValues", side: nil, fields: [
                "module": .text(module), "value": .text(name),
                "syntax": syntax.map { .number($0) } ?? .null, "index": index.map { .number($0) } ?? .null
            ])
        }
    }

    /// An index-only edge's item, between two of `Core`'s types.
    private struct EdgeRow {
        /// The owner's path.
        let source: String
        /// The referenced type's path.
        let target: String
        /// The merged rows.
        let rows: Double
        /// The bits' names.
        let mask: [String]
        /// The first place.
        let place: Model.Place?

        /// The item.
        var item: Model.Item {
            .init(family: "edges", side: "index", fields: [
                "from": .endpoint(Samples.end("Core", source)), "to": .endpoint(Samples.end("Core", target)),
                "rows": .number(rows), "mask": .texts(mask), "file": .optional(place?.file),
                "line": .count(place?.line), "column": .count(place?.column)
            ])
        }
    }

    /// The module edges of `values`: `Core` has edges to `Ext` and `Dep`,
    /// and from `Ext`, the plugin `Tool` and the test target `CoreTests`;
    /// the other test target imports `Tool`.
    private static func valueFacts() -> Facts {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.moduleEdges = [
            ("Core", "Ext", true), ("Core", "Dep", false), ("Ext", "Core", true), ("Tool", "Core", true),
            ("CoreTests", "Core", true), ("ExtTests", "Tool", true), ("ExtTests", "Shim", true)
        ].map { source, target, isPackage in
            .init(sourceModule: source, targetModule: target, isPackage: isPackage, references: nil, files: 1)
        }
        return facts
    }

    /// The rows of `indexEdges`: `Alpha → Beta` in two files, with a third
    /// row that isn't an edge; `Alpha → Gamma` at three places of one file;
    /// `Alpha → Delta` with one place missing; `Beta → Gamma` with none;
    /// `Beta → Delta` in two files whose names NFC orders the other way;
    /// `Gamma → Delta` in one file name spelled in two forms, whose code
    /// points differ; and `Beta → Alpha`, which the syntax side has too.
    private static func edgeRows() -> [CrossCheckReference.TypeEdgeRow] {
        let alpha = Samples.key("Core", "Alpha")
        let beta = Samples.key("Core", "Beta")
        let gamma = Samples.key("Core", "Gamma")
        let delta = Samples.key("Core", "Delta")
        let plain = Mask.edge | Mask.sameTarget
        return [
            Samples.row(alpha, beta, mask: plain | Mask.typeMention | Mask.sitePlain, at: .init("a.swift", 1, 1)),
            Samples.row(alpha, beta, mask: plain | Mask.member | Mask.siteAttributeName, at: .init("Z.swift", 9, 8)),
            Samples.row(alpha, beta, mask: Mask.sameTarget | Mask.nested, at: .init("A.swift", 1, 1)),
            Samples.row(alpha, gamma, mask: plain, at: .init("a.swift", 10, 1)),
            Samples.row(alpha, gamma, mask: plain, at: .init("a.swift", 3, 10)),
            Samples.row(alpha, gamma, mask: plain, at: .init("a.swift", 3, 9)),
            Samples.row(alpha, delta, mask: plain, at: nil),
            Samples.row(alpha, delta, mask: plain | Mask.implicit, at: .init("b.swift", 5, 6)),
            Samples.row(beta, gamma, mask: plain, at: nil),
            Samples.row(beta, gamma, mask: plain, at: nil),
            Samples.row(beta, delta, mask: plain, at: .init("Zf.swift", 1, 1)),
            Samples.row(beta, delta, mask: plain, at: .init("Ze\u{301}.swift", 4, 2)),
            Samples.row(gamma, delta, mask: plain, at: .init("Z\u{E9}.swift", 1, 1)),
            Samples.row(gamma, delta, mask: plain, at: .init("Ze\u{301}.swift", 6, 3)),
            Samples.row(beta, alpha, mask: plain, at: .init("a.swift", 1, 1))
        ]
    }

    /// Design §9.1's fixture: the model gives every item of the block, and
    /// each family and side is there. The fixture's test target has 4 edges:
    /// `HelperA` and `HelperB` name each other, and the suite's one test
    /// calls both their initialisers.
    @Test("the Coupling fixture's T1 block has the model's items, with its fields")
    func fixtureBlock() async throws {
        var facts: CrossCheckFacts?
        var block: CrossCheckReport?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            facts = CrossCheckFacts(report: outcome.report)
            block = outcome.report.syntaxCoupling?.crossCheck
        }
        let read = try #require(facts)
        let expected = Model.items(of: CrossCheckFactsGen.reference(read))
        let listed = Model.items(of: try #require(block), against: expected)

        let differing = Set(expected).symmetricDifference(listed)
        #expect(differing.isEmpty, "\(differing.map(\.description).sorted().joined(separator: "\n"))")
        #expect(Model.tally(expected) == Model.tally(listed))
        #expect(Set(expected.map { [$0.family, $0.side ?? "-"] }) == [
            ["modulePairs", "index"], ["modulePairs", "syntax"], ["moduleValues", "-"], ["edges", "index"],
            ["edges", "syntax"], ["referrers", "index"], ["referrers", "syntax"], ["cycles", "index"],
            ["testModules", "syntax"]
        ])
        #expect(expected.filter { $0.family == "testModules" } == [
            .init(family: "testModules", side: "syntax", fields: [
                "module": .text("CouplingCoreTests"), "syntaxEdges": .number(4)
            ])
        ])
    }

    @Test("one-sided pairs give their fields, less self pairs and implicit modules")
    func pairs() {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.moduleEdges = [
            .init(sourceModule: "Core", targetModule: "Ext", isPackage: true, references: 5, files: 2),
            .init(sourceModule: "Core", targetModule: "Dep", isPackage: false, references: nil, files: 3),
            .init(sourceModule: "Ext", targetModule: "Core", isPackage: true, references: 1, files: 4)
        ]
        facts.syntaxPairs = ["Core", "Swift", "_Concurrency", "_StringProcessing", "Foundation"].map { imported in
            .init(
                sourceModule: "Core",
                targetModule: imported,
                facts: 6,
                conditionalFacts: 2,
                exportedFacts: 1,
                conditions: ["DEBUG", "os(macOS)"],
                files: 3
            )
        } + [
            .init(
                sourceModule: "Ext",
                targetModule: "Core",
                facts: 1,
                conditionalFacts: 0,
                exportedFacts: 0,
                conditions: [],
                files: 1
            )
        ]

        #expect(Samples.gives(facts, family: "modulePairs", [
            .init(family: "modulePairs", side: "index", fields: [
                "fromModule": .text("Core"), "toModule": .text("Ext"), "edgeKind": .text("package"),
                "references": .number(5), "files": .number(2)
            ]),
            .init(family: "modulePairs", side: "index", fields: [
                "fromModule": .text("Core"), "toModule": .text("Dep"), "edgeKind": .text("dependency"),
                "references": .null, "files": .number(3)
            ]),
            .init(family: "modulePairs", side: "syntax", fields: [
                "fromModule": .text("Core"), "toModule": .text("Foundation"), "facts": .number(6),
                "conditionalFacts": .number(2), "exportedFacts": .number(1),
                "conditions": .texts(["DEBUG", "os(macOS)"]), "files": .number(3)
            ])
        ]))
    }

    @Test("each value that differs is an item with both numbers, instability by its bits")
    func values() {
        var facts = Self.valueFacts()
        facts.syntaxValues = [
            "Core": .init(ceAll: 4, cePackage: 3, caDirect: 1, caTests: 5, instability: 0.75),
            "Ext": .init(ceAll: 1, cePackage: 1, caDirect: 1, caTests: 0, instability: 0.5),
            "Tool": .init(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 1, instability: nil),
            "CoreTests": .init(ceAll: 2, cePackage: 1, caDirect: 0, caTests: 0, instability: 1),
            "ExtTests": .init(ceAll: 2, cePackage: 0, caDirect: 0, caTests: 0, instability: nil)
        ]
        let expected = [
            ValueRow(module: "Core", name: "ceAll", syntax: 4, index: 2),
            ValueRow(module: "Core", name: "cePackage", syntax: 3, index: 1),
            ValueRow(module: "Core", name: "caDirect", syntax: 1, index: 2),
            ValueRow(module: "Core", name: "caTests", syntax: 5, index: 1),
            ValueRow(module: "Core", name: "instability", syntax: 0.75, index: 1.0 / 3.0),
            ValueRow(module: "Tool", name: "instability", syntax: nil, index: 1),
            ValueRow(module: "CoreTests", name: "ceAll", syntax: 2, index: 1),
            ValueRow(module: "ExtTests", name: "cePackage", syntax: 0, index: 1),
            ValueRow(module: "ExtTests", name: "instability", syntax: nil, index: 1)
        ]

        #expect(Samples.gives(facts, family: "moduleValues", expected.map(\.item)))
    }

    @Test("instability has no index value without edges, and minus zero isn't zero")
    func instabilityCorners() {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.moduleEdges = [
            .init(sourceModule: "Tool", targetModule: "Ext", isPackage: true, references: 1, files: 1)
        ]
        facts.syntaxValues = [
            "Core": .init(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0, instability: 0),
            "CoreTests": .init(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0, instability: nil),
            "Ext": .init(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0, instability: -0.0)
        ]

        #expect(Samples.gives(facts, family: "moduleValues", [
            ValueRow(module: "Core", name: "instability", syntax: 0, index: nil),
            ValueRow(module: "Ext", name: "instability", syntax: -0.0, index: 0)
        ].map(\.item)))
    }

    @Test("an index edge merges its `edge` rows: their number, their bits and their first place")
    func indexEdges() {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.typeEdges = Self.edgeRows()
        facts.syntaxEdges = [
            Samples.edge(
                Samples.identity(Samples.key("Core", "Beta"), in: ""),
                Samples.identity(Samples.key("Core", "Alpha"), in: ""),
                alias: false,
                at: nil,
                targetClass: "concrete"
            )
        ]
        let plain = ["edge", "sameTarget"]
        let merged = ["edge", "sameTarget", "typeMention", "sitePlain", "member", "siteAttributeName"]
        let expected = [
            EdgeRow(source: "Alpha", target: "Beta", rows: 2, mask: merged, place: .init("Z.swift", 9, 8)),
            EdgeRow(source: "Alpha", target: "Gamma", rows: 3, mask: plain, place: .init("a.swift", 3, 9)),
            EdgeRow(
                source: "Alpha",
                target: "Delta",
                rows: 2,
                mask: plain + ["implicit"],
                place: .init("b.swift", 5, 6)
            ),
            EdgeRow(source: "Beta", target: "Gamma", rows: 2, mask: plain, place: nil),
            EdgeRow(source: "Beta", target: "Delta", rows: 2, mask: plain, place: .init("Ze\u{301}.swift", 4, 2)),
            EdgeRow(source: "Gamma", target: "Delta", rows: 2, mask: plain, place: .init("Ze\u{301}.swift", 6, 3))
        ]

        #expect(Samples.gives(facts, family: "edges", expected.map(\.item)))
    }
}
