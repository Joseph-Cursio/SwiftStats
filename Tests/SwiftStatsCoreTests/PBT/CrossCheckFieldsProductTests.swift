//
//  CrossCheckFieldsProductTests.swift
//  SwiftStatsCoreTests
//
//  The product's items in the form of `CrossCheckFieldsModel` (M7b PBT
//  round 2, design §4.1): one item of each family and side, built by hand
//  with every field unlike the others, and the fields M7b's design §6.6
//  names for it; and an edge merged from two into types of unlike classes.
//

@testable import SwiftStatsCore
import Testing

/// A product item keeps every field under its name in the model's form.
@Suite("Cross-check fields model: product form")
struct CrossCheckFieldsProductTests {
    private typealias Model = CrossCheckFieldsModel

    /// A product endpoint and what it reads in the model's form.
    private struct End {
        /// The product's endpoint.
        let given: CrossCheckEndpoint
        /// The model's.
        let read: Model.Endpoint
    }

    /// A file-scoped local type that three types share.
    private static let box = End(
        given: .init(
            module: "Core",
            typePath: "Box",
            typeFile: "Box.swift",
            kindClass: .nominal,
            localTo: "run",
            sharedBy: 3
        ),
        read: .init(
            module: "Core",
            typePath: "Box",
            typeFile: "Box.swift",
            kindClass: "nominal",
            localTo: "run",
            sharedBy: 3
        )
    )
    /// An extension group.
    private static let array = End(
        given: .init(module: "Ext", typePath: "Array", typeFile: "", kindClass: .group, localTo: nil, sharedBy: nil),
        read: .init(
            module: "Ext",
            typePath: "Array",
            typeFile: "",
            kindClass: "extensionGroup",
            localTo: nil,
            sharedBy: nil
        )
    )

    /// The model's form of the item with `detail`.
    private static func form(_ detail: CrossCheckItem.Detail) -> Model.Item {
        Model.item(CrossCheckItem(kind: .unclassified, detail: detail))
    }

    /// Two functions, each with a local `Zed` naming its own local `Bolt`, a
    /// caseless enum in the first and a struct in the second, so the first's
    /// class is the later one by name. The second's edge is stored first, and
    /// its place is the earlier one. The drawn facts merge unlike classes in
    /// only 3 of `CrossCheckFactsGenTests`' 1,000 draws, too few to require,
    /// so this example is what guards the class.
    private static func unlikeBolts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        for (function, targetClass) in [("Core.second()", "concrete"), ("Core.first()", "namespace")] {
            let zed = CrossCheckSamples.local("Core", "Zed", in: function)
            let bolt = CrossCheckSamples.local("Core", "Bolt", in: function)
            facts.addSyntax(zed)
            facts.addSyntax(bolt)
            facts.syntaxEdges.append(.init(
                source: zed,
                target: bolt,
                kinds: ["stored_property"],
                targetClass: targetClass,
                aliasOnly: false,
                references: 1,
                conditionalReferences: 0,
                file: "Ring.swift",
                line: facts.syntaxEdges.count + 1
            ))
        }
        return facts
    }

    @Test("module items")
    func modules() {
        #expect(Self.form(.indexPair(
            .init(fromModule: "Core", toModule: "Ext", edgeKind: "package", references: 5, files: 2)
        )) == .init(family: "modulePairs", side: "index", fields: [
            "fromModule": .text("Core"), "toModule": .text("Ext"), "edgeKind": .text("package"),
            "references": .number(5), "files": .number(2)
        ]))
        #expect(Self.form(.syntaxPair(
            .init(
                fromModule: "Core",
                toModule: "Ext",
                facts: 7,
                conditionalFacts: 3,
                exportedFacts: 2,
                conditions: ["DEBUG"],
                files: 4
            )
        )) == .init(family: "modulePairs", side: "syntax", fields: [
            "fromModule": .text("Core"), "toModule": .text("Ext"), "facts": .number(7),
            "conditionalFacts": .number(3), "exportedFacts": .number(2), "conditions": .texts(["DEBUG"]),
            "files": .number(4)
        ]))
        #expect(Self.form(.moduleValue(
            .init(module: "Core", value: "instability", syntax: 0.25, index: nil, explainedBy: [])
        )) == .init(family: "moduleValues", side: nil, fields: [
            "module": .text("Core"), "value": .text("instability"), "syntax": .number(0.25), "index": .null
        ]))
        #expect(Self.form(.testModule(
            .init(module: "CoreTests", syntaxEdges: 6)
        )) == .init(family: "testModules", side: "syntax", fields: [
            "module": .text("CoreTests"), "syntaxEdges": .number(6)
        ]))
    }

    @Test("""
        an edge merged from two into types of unlike classes has the first's class, in identity order, though it \
        shows the other's place
        """)
    func localClasses() {
        var facts = Self.unlikeBolts()
        for _ in 0..<2 {
            let expected = Model.items(of: CrossCheckFactsGen.reference(facts))
            let found = Model.items(of: CrossCheck.make(facts))
            let edges = found.filter { $0.family == "edges" }

            #expect(edges.map { $0.fields["targetClass"] } == [.text("namespace")])
            #expect(edges.map { $0.fields["line"] } == [.number(1)])
            #expect(Model.tally(found) == Model.tally(expected))
            facts.syntaxEdges.reverse()
        }
    }

    @Test("edge items")
    func edges() {
        #expect(Self.form(.indexEdge(
            .init(
                source: Self.box.given,
                target: Self.array.given,
                rows: 2,
                mask: ["edge", "member"],
                file: "a.swift",
                line: 8,
                column: 9
            )
        )) == .init(family: "edges", side: "index", fields: [
            "from": .endpoint(Self.box.read), "to": .endpoint(Self.array.read), "rows": .number(2),
            "mask": .texts(["edge", "member"]), "file": .text("a.swift"), "line": .number(8), "column": .number(9)
        ]))
        #expect(Self.form(.syntaxEdge(
            .init(
                source: Self.array.given,
                target: Self.box.given,
                kinds: ["body"],
                targetClass: "view",
                aliasOnly: true,
                references: 4,
                file: "a.swift",
                line: 8
            )
        )) == .init(family: "edges", side: "syntax", fields: [
            "from": .endpoint(Self.array.read), "to": .endpoint(Self.box.read), "kinds": .texts(["body"]),
            "targetClass": .text("view"), "aliasOnly": .flag(true), "references": .number(4),
            "file": .text("a.swift"), "line": .number(8)
        ]))
    }

    @Test("referrer items, with the one of `from` and `fromContainer` they have, and cycle items")
    func referrersAndCycles() {
        #expect(Self.form(.indexReferrer(
            .init(
                target: Self.box.given,
                source: Self.array.given,
                fromContainer: nil,
                mask: ["sameTarget"],
                file: "a.swift",
                line: 8,
                column: 9
            )
        )) == .init(family: "referrers", side: "index", fields: [
            "to": .endpoint(Self.box.read), "from": .endpoint(Self.array.read), "mask": .texts(["sameTarget"]),
            "file": .text("a.swift"), "line": .number(8), "column": .number(9)
        ]))
        #expect(Self.form(.indexReferrer(
            .init(
                target: Self.box.given,
                source: nil,
                fromContainer: "file:a.swift",
                mask: [],
                file: nil,
                line: nil,
                column: nil
            )
        )) == .init(family: "referrers", side: "index", fields: [
            "to": .endpoint(Self.box.read), "fromContainer": .text("file:a.swift"), "mask": .texts([]),
            "file": .null, "line": .null, "column": .null
        ]))
        #expect(Self.form(.syntaxReferrer(
            .init(target: Self.box.given, source: Self.array.given)
        )) == .init(family: "referrers", side: "syntax", fields: [
            "to": .endpoint(Self.box.read), "from": .endpoint(Self.array.read)
        ]))
        #expect(Self.form(.cycle(
            .init(members: [Self.box.given, Self.array.given], overlapping: [[Self.array.given], [Self.box.given]]),
            side: .syntax
        )) == .init(family: "cycles", side: "syntax", fields: [
            "members": .endpoints([Self.box.read, Self.array.read]),
            "overlapping": .cycles([[Self.array.read], [Self.box.read]])
        ]))
    }
}
