//
//  CrossCheckFieldsProductTests.swift
//  SwiftStatsCoreTests
//
//  The product's items in the form of `CrossCheckFieldsModel` (M7b PBT
//  round 2, design §4.1): one item of each family and side, built by hand
//  with every field unlike the others, and the fields M7b's design §6.6
//  names for it; and an edge whose target class the design leaves open.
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

    /// The block of one syntax-only edge from `box` to `array`, of class
    /// `targetClass`.
    private static func block(_ targetClass: String?) -> CrossCheckReport {
        let edge = CrossCheckSyntaxEdge(
            source: box.given,
            target: array.given,
            kinds: ["body"],
            targetClass: targetClass,
            aliasOnly: false,
            references: 2,
            file: nil,
            line: nil
        )
        let item = CrossCheckItem(kind: .identityShared, detail: .syntaxEdge(edge))
        return CrossCheckReport(notCompared: nil, agreements: [], excluded: nil, items: [item])
    }

    /// Two functions, each with a local `Zed` naming its own local `Bolt`, a
    /// struct in the first and a caseless enum in the second.
    private static func unlikeBolts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        for (function, targetClass) in [("Core.first()", "concrete"), ("Core.second()", "namespace")] {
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

    @Test("the cross-check's edge merged from two into local types of unlike classes has the model's fields")
    func localClasses() {
        let facts = Self.unlikeBolts()
        let expected = Model.items(of: CrossCheckFactsGen.reference(facts))
        let edges = expected.filter { $0.family == "edges" }

        #expect(edges.map { $0.fields["targetClass"] } == [.undecided(["concrete", "namespace"])])
        #expect(Model.tally(Model.items(of: CrossCheck.make(facts), against: expected)) == Model.tally(expected))
    }

    @Test("an edge whose class the model leaves undecided may have any of those it names, and no other")
    func undecidedClass() {
        let given = Model.items(of: Self.block("view"))
        let fields = given[0].fields.merging(["targetClass": .undecided(["view", nil])]) { $1 }
        let expected = [Model.Item(family: "edges", side: "syntax", fields: fields)]

        #expect(Model.items(of: Self.block("view"), against: expected) == expected)
        #expect(Model.items(of: Self.block(nil), against: expected) == expected)
        let other = Model.items(of: Self.block("concrete"))
        #expect(Model.items(of: Self.block("concrete"), against: expected) == other)
        #expect(Model.items(of: Self.block("view"), against: given) == given)
        #expect(Model.items(of: Self.block("view"), against: other) == given)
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
