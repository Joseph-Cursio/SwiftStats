//
//  CrossCheckFieldsMergeTests.swift
//  SwiftStatsCoreTests
//
//  Hand-worked syntax edges, test modules and referrers for
//  `CrossCheckFieldsModel` (M7b design §6.2.3, §6.2.4, §6.6). Two local
//  types `Collector`, in the functions `first` and `second`, share one
//  key, so their edges to one type are one edge.
//

@testable import SwiftStatsCore
import Testing

/// The fields model agrees with hand-worked merges (design D12: a
/// reference has examples of its own).
@Suite("Cross-check fields model: merges")
struct CrossCheckFieldsMergeTests {
    private typealias Facts = CrossCheckReference.Facts
    private typealias Identity = CrossCheckReference.Identity
    private typealias Key = CrossCheckReference.Key
    private typealias Mask = CrossCheckReference.Mask
    private typealias Model = CrossCheckFieldsModel
    private typealias Samples = CrossCheckFieldsSamples

    /// The `Collector` local to `function`.
    private static func collector(_ function: String) -> Identity {
        Samples.identity(Samples.key("Core", "Collector"), in: function)
    }

    /// The identity of the nominal type `path` of `Core`, not local.
    private static func core(_ path: String) -> Identity {
        Samples.identity(Samples.key("Core", path), in: "")
    }

    /// The item of the merged `Collector`s' edge to `Core`'s `target`.
    private static func collectorItem(
        _ target: String,
        targetClass: String?,
        alias: Bool,
        at place: Model.Place?
    ) -> Model.Item {
        .init(family: "edges", side: "syntax", fields: [
            "from": .endpoint(Samples.shared("Collector")), "to": .endpoint(Samples.end("Core", target)),
            "kinds": .texts(["body"]),
            "targetClass": .optional(targetClass), "aliasOnly": .flag(alias), "references": .number(2),
            "file": .optional(place?.file), "line": .count(place?.line)
        ])
    }

    /// The rows to `Ledger`: two of `Shop`, one of them nested and no edge;
    /// a free function's, with no place; `Ext.Auditor`'s from both targets;
    /// `Ext.Clerk`'s from another target only; and `Till`'s, which the
    /// syntax side has too.
    private static func ledgerRows() -> [CrossCheckReference.TypeEdgeRow] {
        let ledger = Samples.key("Core", "Ledger")
        let shop = Samples.key("Core", "Shop")
        let both = Mask.sameTarget | Mask.otherTarget
        return [
            Samples.row(shop, ledger, mask: Mask.sameTarget | Mask.nested, at: .init("a.swift", 2, 2)),
            Samples.row(
                shop,
                ledger,
                mask: Mask.edge | Mask.sameTarget | Mask.member,
                at: .init("a.swift", 2, 1)
            ),
            .init(
                target: ledger,
                source: nil,
                container: "symbol:s:free",
                mask: Mask.sameTarget | Mask.typeMention | Mask.sitePlain,
                file: nil,
                line: nil,
                column: nil
            ),
            Samples.row(Samples.key("Ext", "Auditor"), ledger, mask: both, at: .init("e.swift", 1, 4)),
            Samples.row(Samples.key("Ext", "Clerk"), ledger, mask: Mask.otherTarget, at: .init("e.swift", 1, 5)),
            Samples.row(Samples.key("Core", "Till"), ledger, mask: Mask.sameTarget, at: .init("t.swift", 1, 1))
        ]
    }

    @Test("merged syntax edges unite their kinds, sum their references and are aliases only together")
    func syntaxEdgeMerge() {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.syntaxTypes = ["first", "second"].map { Samples.syntaxType(Self.collector($0)) }
        facts.syntaxEdges = [
            .init(
                source: Self.collector("first"),
                target: Self.core("Ledger"),
                kinds: ["body", "wrapper"],
                targetClass: "protocol",
                aliasOnly: true,
                references: 2,
                conditionalReferences: 0,
                file: "a.swift",
                line: 1
            ),
            .init(
                source: Self.collector("second"),
                target: Self.core("Ledger"),
                kinds: ["body", "conformance"],
                targetClass: "protocol",
                aliasOnly: false,
                references: 3,
                conditionalReferences: 0,
                file: "Z.swift",
                line: 8
            )
        ]

        #expect(Samples.gives(facts, family: "edges", [
            .init(family: "edges", side: "syntax", fields: [
                "from": .endpoint(Samples.shared("Collector")), "to": .endpoint(Samples.end("Core", "Ledger")),
                "kinds": .texts(["body", "conformance", "wrapper"]), "targetClass": .text("protocol"),
                "aliasOnly": .flag(false), "references": .number(5), "file": .text("Z.swift"), "line": .number(8)
            ])
        ]))
    }

    /// To `Placed`, only the second has a place; to `Lined`, the second's
    /// line is earlier; to `Tied`, both have one place, and to `Nowhere`
    /// neither has one. Each target has one class, or none. Each pair is
    /// listed with `second` first, then with `first` first.
    @Test("a merged syntax edge has its first place, and its target's class")
    func syntaxEdgePlaces() {
        let first = Self.collector("first")
        let second = Self.collector("second")
        let lined = Self.core("Lined")
        var facts = Facts()
        facts.targets = Samples.targets
        facts.syntaxTypes = [Samples.syntaxType(first), Samples.syntaxType(second)]
        facts.syntaxEdges = [
            Samples.edge(second, Self.core("Placed"), alias: true, at: .init("b.swift", 7, nil), targetClass: "view"),
            Samples.edge(first, Self.core("Placed"), alias: true, at: nil, targetClass: "view"),
            Samples.edge(second, lined, alias: false, at: .init("b.swift", 3, nil), targetClass: "namespace"),
            Samples.edge(first, lined, alias: true, at: .init("b.swift", 10, nil), targetClass: "namespace"),
            Samples.edge(second, Self.core("Tied"), alias: true, at: .init("b.swift", 4, nil), targetClass: "concrete"),
            Samples.edge(first, Self.core("Tied"), alias: false, at: .init("b.swift", 4, nil), targetClass: "concrete"),
            Samples.edge(second, Self.core("Nowhere"), alias: false, at: nil, targetClass: nil),
            Samples.edge(first, Self.core("Nowhere"), alias: false, at: nil, targetClass: nil)
        ]

        let expected = [
            Self.collectorItem("Placed", targetClass: "view", alias: true, at: .init("b.swift", 7, nil)),
            Self.collectorItem("Lined", targetClass: "namespace", alias: false, at: .init("b.swift", 3, nil)),
            Self.collectorItem("Tied", targetClass: "concrete", alias: false, at: .init("b.swift", 4, nil)),
            Self.collectorItem("Nowhere", targetClass: nil, alias: false, at: nil)
        ]

        #expect(Samples.gives(facts, family: "edges", expected))
        facts.syntaxEdges.reverse()
        #expect(Samples.gives(facts, family: "edges", expected))
    }

    /// Each function's `Collector` names that function's own `Bolt`, a
    /// caseless enum in `first` and a struct in `second`, whose place is the
    /// earlier one and whose class comes first by name.
    @Test("an edge merged from two into local types of unlike classes has the class of the first in identity order")
    func targetClasses() {
        let functions = [(name: "first", own: "namespace", line: 9), (name: "second", own: "concrete", line: 4)]
        let bolt = Samples.key("Core", "Bolt")
        var facts = Facts()
        facts.targets = Samples.targets
        facts.syntaxTypes = functions.flatMap { function in
            [Self.collector(function.name), Samples.identity(bolt, in: function.name)].map(Samples.syntaxType)
        }
        facts.syntaxEdges = functions.map { function in
            let target = Samples.identity(bolt, in: function.name)
            return Samples.edge(
                Self.collector(function.name),
                target,
                alias: false,
                at: .init("a.swift", function.line, nil),
                targetClass: function.own
            )
        }
        let expected = [
            Model.Item(family: "edges", side: "syntax", fields: [
                "from": .endpoint(Samples.shared("Collector")), "to": .endpoint(Samples.shared("Bolt")),
                "kinds": .texts(["body"]), "targetClass": .text("namespace"),
                "aliasOnly": .flag(false), "references": .number(2), "file": .text("a.swift"), "line": .number(4)
            ])
        ]

        #expect(Samples.gives(facts, family: "edges", expected))
        facts.syntaxEdges.reverse()
        #expect(Samples.gives(facts, family: "edges", expected))
    }

    /// The test target's three edges: between its own types, and one each
    /// way with `Core`, which no scan gives.
    @Test("a test target's edges are one item with their number, and no edge or referrer")
    func testModules() {
        let helper = Samples.identity(Samples.key("CoreTests", "Helper"), in: "")
        let stub = Samples.identity(Samples.key("CoreTests", "Stub"), in: "")
        var facts = Facts()
        facts.targets = Samples.targets
        let ends = [(helper, stub), (helper, Self.core("Ledger")), (Self.core("Ledger"), stub)]
        facts.syntaxEdges = ends.map { source, target in
            Samples.edge(source, target, alias: false, at: nil, targetClass: nil)
        }
        let expected = Model.Item(family: "testModules", side: "syntax", fields: [
            "module": .text("CoreTests"), "syntaxEdges": .number(3)
        ])

        #expect(Model.items(of: facts) == [expected])
    }

    @Test("a referrer is a type or a container, from the `sameTarget` rows or a syntax source, groups included")
    func referrers() {
        let ledger = Self.core("Ledger")
        let array = Identity(
            key: Key(module: "Core", typePath: "Array", typeFile: "", isGroup: true),
            localTo: ""
        )
        var facts = Facts()
        facts.targets = Samples.targets
        facts.typeEdges = Self.ledgerRows()
        facts.syntaxEdges = [
            Samples.edge(Self.core("Till"), ledger, alias: false, at: nil, targetClass: nil),
            Samples.edge(array, ledger, alias: false, at: .init("a.swift", 1, nil), targetClass: nil),
            Samples.edge(ledger, array, alias: false, at: nil, targetClass: nil)
        ]
        let target = Model.Value.endpoint(Samples.end("Core", "Ledger"))
        let group = Model.Endpoint(
            module: "Core",
            typePath: "Array",
            typeFile: "",
            kindClass: "extensionGroup",
            localTo: nil,
            sharedBy: nil
        )

        #expect(Samples.gives(facts, family: "referrers", [
            .init(family: "referrers", side: "index", fields: [
                "to": target, "from": .endpoint(Samples.end("Core", "Shop")),
                "mask": .texts(["edge", "sameTarget", "nested", "member"]),
                "file": .text("a.swift"), "line": .number(2), "column": .number(1)
            ]),
            .init(family: "referrers", side: "index", fields: [
                "to": target, "fromContainer": .text("symbol:s:free"),
                "mask": .texts(["sameTarget", "typeMention", "sitePlain"]),
                "file": .null, "line": .null, "column": .null
            ]),
            .init(family: "referrers", side: "index", fields: [
                "to": target, "from": .endpoint(Samples.end("Ext", "Auditor")),
                "mask": .texts(["sameTarget", "otherTarget"]),
                "file": .text("e.swift"), "line": .number(1), "column": .number(4)
            ]),
            .init(family: "referrers", side: "syntax", fields: ["to": target, "from": .endpoint(group)])
        ]))
    }
}
