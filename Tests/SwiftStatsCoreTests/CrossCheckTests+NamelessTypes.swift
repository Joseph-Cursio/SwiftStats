//
//  CrossCheckTests+NamelessTypes.swift
//  SwiftStatsCoreTests
//
//  Types and functions whose path is empty, or ends in an empty part (M7b,
//  design §6.3): a type record's last name component, and a function
//  record whose type path says nothing.
//

@testable import SwiftStatsCore
import Testing

/// Swift doesn't parse a block under a false `#if compiler(>=99)`, while
/// the syntax side reads it, so a package that builds can hold a type with
/// no name: its type record is named "", or `Holder.` inside `Holder`, and
/// its methods' type path is "". Rule 1 still finds its record, and a type
/// path of "" is none for rules 12 and 13.
extension CrossCheckTests {
    /// A source whose unparsed block declares a nameless type and one
    /// nested in `Holder`, each naming `Alpha`.
    private static let namelessSource = """
        struct Alpha {}
        #if compiler(>=99)
        struct { var first: Alpha }
        struct Holder {
            struct { var second: Alpha }
        }
        #endif

        """
    /// The function record both local types below are in.
    private static let scope = "Core::::make()"

    @Test("rule 1 from source: a nameless type under an #if, at the top or nested, is buildConfiguration")
    func namelessTypeCondition() throws {
        var facts = try Self.sourceFacts(Self.namelessSource, owner: "Alpha")
        facts.indexTypes.removeAll { $0.module == "Lib" && $0.typePath != "Alpha" }
        facts.typeEdges = []

        #expect(Self.edgeKinds(facts) == ["syntax  buildConfiguration", "syntax Holder. buildConfiguration"])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 12: two local types of a function whose type path is empty share no nesting family through it")
    func namelessFamily() {
        let left = CrossCheckSamples.local("Core", "Left", in: Self.scope)
        let right = CrossCheckSamples.local("Core", "Right", in: Self.scope)
        var facts = CrossCheckSamples.facts()
        facts.addBoth(left)
        facts.addBoth(right)
        facts.typeEdges = [CrossCheckSamples.row(left, right, mask: CrossCheckSamples.plainMention)]
        facts.functionTypes[Self.scope] = Self.function("", typeFile: nil, parentKey: nil)
        var named = facts
        named.functionTypes[Self.scope] = Self.function("Host", typeFile: nil, parentKey: nil)

        #expect(Self.listings(facts, in: .edges) == [Self.edgeListing("index", .unclassified, left, right)])
        #expect(Self.listings(named, in: .edges) == [Self.edgeListing("index", .nestingFamily, left, right)])
        #expect([facts, named].allSatisfy(Self.matchesReference))
    }

    @Test("rule 13: an empty type path is no owner, so the innermost type record holding L's gives it")
    func namelessOwner() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let seed = CrossCheckSamples.local("Core", "Seed", in: Self.scope)
        var facts = Self.ownedFacts(seed, file: "Host.swift", line: 3, owner: host)
        facts.functionTypes[Self.scope] = Self.function("", typeFile: nil, parentKey: nil)
        facts.typeRecords = [
            CrossCheckSamples.record("Core", "Host", file: "Host.swift", lines: 1...8, ifConfig: false),
            CrossCheckSamples.record(of: seed, file: "Host.swift", lines: 3...5, ifConfig: false)
        ]

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.localTypePlacement, local: seed, owner: host))
        #expect(Self.matchesReference(facts))
    }
}
