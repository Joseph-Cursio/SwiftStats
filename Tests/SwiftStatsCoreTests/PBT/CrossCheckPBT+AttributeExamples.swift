//
//  CrossCheckPBT+AttributeExamples.swift
//  SwiftStatsCoreTests
//
//  Rule 16's named examples (M7b, design erratum E10, §9.1), each calling
//  the reference comparison: the Coupling fixture's three types named only
//  as an attribute, each an index-only edge and its referrer, and the
//  stored property's wrapper, which agrees and gives no item; a hand-built
//  cycle closed by one index-only edge, under each mix of site bits; a
//  cycle closed by two such edges, which takes the first of their kinds;
//  and the mask's bits as the reference's copy of §5.2's table has them.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// The fixture's pairs that name the target only as an attribute, as
    /// `<owner> <target>`: a result builder, a global actor and a property
    /// wrapper on a local variable (§9.1's `attributeName` row).
    static let attributePairs = ["Receipt LineBuilder", "Teller DeskActor", "Dial Clamped"]

    /// Mixes of type-mention sites, with any other reference bits, and the
    /// kind an index-only edge of each has by rules 14 to 16.
    static let attributeMixes: [(bits: TypeEdgeMask, kind: CrossCheckReference.Kind)] = [
        ([.siteAttributeName], .attributeName),
        ([.siteAttributeName, .implicit, .member], .attributeName),
        ([.siteAttributeName, .siteQualifier], .attributeName),
        ([.siteAttributeName, .siteSignature], .attributeName),
        ([.siteAttributeName, .siteExtensionHead], .attributeName),
        ([.siteAttributeName, .siteQualifier, .siteSignature, .siteExtensionHead, .memberCase], .attributeName),
        ([.siteAttributeName, .sitePlain], .unclassified),
        ([.siteAttributeName, .siteSignature, .sitePlain, .implicit, .member], .unclassified),
        ([.siteQualifier], .qualifierReference),
        ([.siteQualifier, .siteSignature], .signatureExpression)
    ]

    @Test("""
        the fixture's types named only as an attribute are attributeName edges and referrers, by the reference and \
        the code; a stored property's wrapper gives no item
        """)
    func fixtureAttributes() async throws {
        let facts = try await Self.fixtureFacts()
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
        let part = { (name: String) in ["CouplingCore", name, "", "nominal"] }
        let pairs = Self.attributePairs.map { $0.split(separator: " ").map { part(String($0)) } }
        let named = items.filter { $0.kind == .attributeName }
        let expected = pairs.flatMap { pair in
            [
                CrossCheckReference.Item(family: .edges, side: .index, kind: .attributeName, key: pair[0] + pair[1]),
                CrossCheckReference.Item(family: .referrers, side: .index, kind: .attributeName, key: pair[1] + pair[0])
            ]
        }
        let wrapper = part("Gauge") + part("Clamped")

        #expect(named.count == expected.count)
        #expect(Set(named) == Set(expected))
        #expect(Self.checkReference(items, CrossCheck.make(facts)))
        #expect(facts.syntaxEdges.contains { $0.source.typePath == "Gauge" && $0.target.typePath == "Clamped" })
        #expect(items.contains { $0.key == wrapper } == false)
        #expect(Set(items.map(\.kind)) == CrossCheckReference.Kind.fixtureTable)
    }

    @Test("""
        an edge naming a type as an attribute is attributeName beside any site but a plain one, and so are its \
        referrer and the cycle it closes
        """, arguments: attributeMixes)
    func attributeCycle(mix: (bits: TypeEdgeMask, kind: CrossCheckReference.Kind)) {
        let placed: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, .typeMention]
        let facts = CrossCheckTests.nestedCycleFacts(placed.union(mix.bits))
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
        let kinds = { (family: CrossCheckReference.Family, side: CrossCheckReference.Side) in
            items.filter { $0.family == family && $0.side == side }.map(\.kind)
        }

        #expect(kinds(.edges, .index) == [mix.kind])
        #expect(kinds(.referrers, .index) == [mix.kind])
        #expect(kinds(.cycles, .index) == [mix.kind])
        #expect(Self.checkReference(items, CrossCheck.make(facts)))
    }

    @Test("a cycle with an attributeName edge and another takes the first of the two kinds in list order")
    func attributeCycleOrder() {
        let placed: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget]
        let beside: [(bits: TypeEdgeMask, kind: CrossCheckReference.Kind)] = [
            ([.typeMention, .siteSignature], .signatureExpression),
            ([.member], .attributeName)
        ]
        for other in beside {
            var facts = CrossCheckTests.nestedCycleFacts(placed.union([.typeMention, .siteAttributeName]))
            facts.typeEdges.append(CrossCheckSamples.row(
                CrossCheckSamples.nominal("Core", "Gamma"),
                CrossCheckSamples.nominal("Core", "Beta"),
                mask: placed.union(other.bits)
            ))
            let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))

            #expect(items.filter { $0.family == .cycles && $0.side == .index }.map(\.kind) == [other.kind])
            #expect(Self.checkReference(items, CrossCheck.make(facts)))
        }
    }

    @Test("the mask's bits are named and numbered as the reference's copy of §5.2's table has them")
    func maskTable() {
        let table = CrossCheckReference.Mask.named

        #expect(TypeEdgeMask.named.map(\.name) == table.map(\.name))
        for (name, bit) in table {
            #expect(TypeEdgeMask(rawValue: bit).names == [name])
        }
    }
}
