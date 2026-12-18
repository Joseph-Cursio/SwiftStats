//
//  CrossCheckTests+EscapedNames.swift
//  SwiftStatsCoreTests
//
//  Escaped type names in the cross-check (M7b, design §6.2, §6.3, erratum
//  E12): a name's dots don't split its path, and rules 12 and 25 compare
//  names without backticks. Each example also checks the property tests'
//  reference.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// `facts`' edge listings, after expecting the reference's items.
    private static func checkedEdges(_ facts: CrossCheckFacts) -> [CrossCheckListing] {
        let reference = CrossCheckFactsGen.reference(facts)
        #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: reference), CrossCheck.make(facts)))
        return Self.listings(facts, in: .edges)
    }

    /// Facts whose only edge is the index's, from `source` to `target`.
    private static func indexEdge(_ source: String, _ target: String) -> CrossCheckFacts {
        let types = [source, target].map { CrossCheckSamples.nominal("Core", $0) }
        var facts = CrossCheckSamples.facts()
        types.forEach { facts.addBoth($0) }
        facts.typeEdges = [CrossCheckSamples.row(types[0], types[1], mask: CrossCheckSamples.plainMention)]
        return facts
    }

    @Test("rule 12: two types are one family by their outermost names, backticks aside", arguments: [
        ("`Default`.One", "`Default`.Two", CrossCheckKind.nestingFamily),
        ("Loose.Pin", "`Loose`", .nestingFamily),
        ("\u{C9}cho.Pin", "`E\u{301}cho`", .nestingFamily),
        ("`v1.0`.One", "`v1.0`.Two", .nestingFamily),
        ("`v1.0`.One", "`v1.1`.Two", .unclassified),
        ("`v1.0`.One", "v1.Two", .unclassified)
    ])
    func escapedFamily(source: String, target: String, kind: CrossCheckKind) {
        let listing = Self.edgeListing(
            "index",
            kind,
            CrossCheckSamples.nominal("Core", source),
            CrossCheckSamples.nominal("Core", target)
        )

        #expect(Self.checkedEdges(Self.indexEdge(source, target)) == [listing])
    }

    @Test("rule 25: a type encloses another by whole names, backticks aside", arguments: [
        ("`Default`", "`Default`.Inputs", CrossCheckKind.typealiasExpansion),
        ("`Loose`", "Loose.Inputs", .typealiasExpansion),
        ("`E\u{301}cho`", "\u{C9}cho.Inputs", .typealiasExpansion),
        ("`v1.0`", "`v1.0`.Inputs", .typealiasExpansion),
        ("v1", "`v1.0`.Inputs", .unclassified)
    ])
    func escapedEncloser(outer: String, inner: String, kind: CrossCheckKind) {
        let types = [outer, inner, "Seed"].map { CrossCheckSamples.nominal("Core", $0) }
        var facts = CrossCheckSamples.facts()
        types.forEach { facts.addBoth($0) }
        facts.syntaxEdges = [
            CrossCheckSamples.edge(types[0], types[2], kinds: ["typealias"], aliasOnly: false),
            CrossCheckSamples.edge(types[1], types[2])
        ]
        let inputs = Self.checkedEdges(facts).filter { $0.key[1] == inner }

        #expect(inputs == [Self.edgeListing("syntax", kind, types[1], types[2])])
    }

    @Test("a type nested in an extension finds its record by its whole last name, dots and all")
    func escapedPrimaryRecord() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let second = CrossCheckSamples.nominal("Core", "Two.`a.b`")
        var facts = Self.unindexedNamesakeFacts([
            Self.firstRecord("Core.Two.`x.b`", isExtension: false, ifConfig: false),
            Self.secondRecord("Core.Two.`a.b`", ifConfig: true)
        ])
        facts.syntaxTypes.removeAll { $0.identity.typePath == "Two.Pair" }
        facts.syntaxTypes.append(Self.placed(second, file: Self.pairsFile, line: 1))
        facts.syntaxEdges = [CrossCheckSamples.edge(second, ledger)]

        #expect(Self.checkedEdges(facts) == [Self.edgeListing("syntax", .buildConfiguration, second, ledger)])
    }

    /// A type record and its syntax type are one key on both sides, so an
    /// edge both sides have gives no item.
    @Test("from source: an edge between escaped types that both sides hold is no item")
    func escapedEdgeAgrees() throws {
        var facts = try Self.sourceFacts(
            "enum `Default` { struct `Type` { let alpha: Alpha } }\nstruct Alpha {}\n",
            owner: "`Default`.`Type`"
        )
        #expect(Self.checkedEdges(facts).isEmpty)

        facts.typeEdges = []
        #expect(Self.edgeKinds(facts) == ["syntax `Default`.`Type` unclassified"])
    }
}
