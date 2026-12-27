//
//  CrossCheckTests+OwnerBounds.swift
//  SwiftStatsCoreTests
//
//  Which types have an owner under the cross-check's rule 13, and which of
//  several type records gives it (M7b, design §6.3, erratum E5), on facts
//  read from source and on hand-built ones.
//

@testable import SwiftStatsCore
import Testing

/// Only a local type has an owner: a type nested in an extension is in no
/// function, so its edges say nothing of the extended type's. An extension
/// group never stands on a type record, though it starts on the line of a
/// type nested in it that has its name. Of the type records holding L's,
/// the innermost is the last to start and, of those, the first to end; one
/// ending where L's ends holds it. Candidates that disagree give none.
///
/// The records of one start and different ends, and of one end, are no
/// scan's facts, nor are two extensions of one range: source whose braces
/// close gives each record a place of its own. They pin the rule's words.
extension CrossCheckTests {
    /// A source whose extension of `Host` holds a type naming `Alpha`.
    private static let extensionNestedSource = """
        struct Host {}
        extension Host { struct Nested { let alpha: Alpha } }
        struct Alpha {}

        """
    /// A source whose extension of `Host` holds a local type naming `Alpha`,
    /// in a static stored property's initial value.
    private static let extensionInitialValueSource = """
        struct Host {}
        extension Host {
            static let value: Int = { struct Reed { let alpha: Alpha }; return 1 }()
        }
        struct Alpha {}

        """
    /// A local type whose `localTo` record gives no owner.
    private static let leaf = CrossCheckSamples.local("Core", "Leaf", in: "Core.helper()")

    /// Facts whose syntax types are `Ledger`, `Core`'s types `owners`, each
    /// on both sides at its line of `Host.swift`, and one `Leaf` at each of
    /// `leaves`; `Leaf` names `Ledger`, and each owner has an index row
    /// `owner → Ledger`. The type records are `records` and `Leaf`'s.
    private static func claimed(
        by owners: KeyValuePairs<String, ClosedRange<Int>>,
        leaves: [ClosedRange<Int>],
        records: [CrossCheckFacts.TypeRecord]
    ) -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        for (name, lines) in owners {
            let owner = CrossCheckSamples.nominal("Core", name)
            facts.syntaxTypes.append(Self.placed(owner, file: "Host.swift", line: lines.lowerBound))
            facts.addIndex(owner, cycle: nil)
            facts.typeEdges.append(CrossCheckSamples.row(owner, ledger, mask: CrossCheckSamples.plainMention))
        }
        facts.syntaxTypes += leaves.map { Self.placed(leaf, file: "Host.swift", line: $0.lowerBound) }
        facts.addIndex(leaf, cycle: nil)
        facts.syntaxEdges = [CrossCheckSamples.edge(leaf, ledger)]
        facts.typeRecords = records + leaves.map { lines in
            CrossCheckSamples.record(of: leaf, file: "Host.swift", lines: lines, ifConfig: false)
        }
        return facts
    }

    /// `Core`'s type records `holders` in `Host.swift`.
    private static func records(_ holders: KeyValuePairs<String, ClosedRange<Int>>) -> [CrossCheckFacts.TypeRecord] {
        holders.map { name, lines in
            CrossCheckSamples.record("Core", name, file: "Host.swift", lines: lines, ifConfig: false)
        }
    }

    /// `Core`'s extension records `holders` in `Host.swift`.
    private static func extensionRecords(
        _ holders: KeyValuePairs<String, ClosedRange<Int>>
    ) -> [CrossCheckFacts.TypeRecord] {
        records(holders).map { record in
            CrossCheckFacts.TypeRecord(
                module: record.module,
                name: record.name,
                file: record.file,
                isExtension: true,
                isLocal: false,
                range: record.range,
                hasIfConfig: false
            )
        }
    }

    /// Whether the product's items and kinds on `facts` are the reference's.
    static func matchesReference(_ facts: CrossCheckFacts) -> Bool {
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
        return CrossCheckPBT.checkReference(items, CrossCheck.make(facts))
    }

    /// The kinds of `facts`' index edges, by source path.
    private static func indexKinds(_ facts: CrossCheckFacts) -> [String: String] {
        let edges = Self.listings(facts, in: .edges).filter { $0.side == "index" }
        return Dictionary(edges.map { ($0.key[1], $0.kind) }) { "\($0), \($1)" }
    }

    @Test("rule 13 from source: a type nested in an extension isn't local, so the extended type isn't its owner")
    func extensionNestedTypeHasNoOwner() throws {
        let facts = try Self.sourceFacts(Self.extensionNestedSource, owner: "Host")

        #expect(Self.edgeKinds(facts) == ["index Host unclassified", "syntax Host.Nested unclassified"])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 13 from source: a local type in an extension's initial value goes to the type the extension names")
    func extensionInitialValueOwnerFromSource() throws {
        let facts = try Self.sourceFacts(Self.extensionInitialValueSource, owner: "Host")

        #expect(Self.edgeKinds(facts) == ["index Host localTypePlacement", "syntax Reed localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 13: an extension group starting on the line of a type of its last name doesn't stand on its record")
    func groupStandsOnNoRecord() {
        var facts = Self.namesakeFacts([
            Self.firstRecord("Pair", isExtension: true, ifConfig: false),
            Self.secondPair(ifConfig: false)
        ])
        facts.syntaxTypes.removeAll { $0.identity.typePath == "One.Pair" }
        facts.syntaxTypes.append(Self.placed(CrossCheckSamples.group("Core", "Pair"), file: Self.pairsFile, line: 1))

        #expect(Self.listings(facts, in: .edges) == Self.namesakeListings(.localTypePlacement))
        #expect(Self.matchesReference(facts))
    }

    /// `Near` is the innermost: `Late` starts with it and ends later, `Early`
    /// ends with it and starts earlier, and `Host` holds them all. `Leaf`
    /// ends with `Near`.
    @Test("rule 13: of the type records holding L's, the owner's is the last to start, then the first to end")
    func innermostOfManyRecords() {
        let holders: KeyValuePairs = ["Host": 1...12, "Early": 2...8, "Late": 3...10, "Near": 3...8]
        let facts = Self.claimed(by: holders, leaves: [5...8], records: Self.records(holders))

        #expect(Self.indexKinds(facts) == [
            "Host": "unclassified",
            "Early": "unclassified",
            "Late": "unclassified",
            "Near": "localTypePlacement"
        ])
        #expect(Self.matchesReference(facts))
    }

    /// The function records up `Leaf`'s chain say `Birch`, two up, and the
    /// extension holding it names `Ash`. No scan says two types of one place;
    /// the rule's steps are told apart by it.
    @Test("rule 13: the first record up the chain with a type path gives the owner before an extension's name does")
    func chainBeforeExtendedType() {
        let apart: KeyValuePairs = ["Ash": 1...4, "Birch": 5...8]
        let extensions = Self.extensionRecords(["Ash": 10...20])
        var facts = Self.claimed(by: apart, leaves: [12...14], records: Self.records(apart) + extensions)
        facts.functionTypes = [
            "Core.helper()": Self.function(nil, typeFile: nil, parentKey: "Core.middle()"),
            "Core.middle()": Self.function(nil, typeFile: nil, parentKey: "Core.Birch.run()"),
            "Core.Birch.run()": Self.function("Birch", typeFile: nil, parentKey: nil)
        ]

        #expect(Self.indexKinds(facts) == ["Ash": "unclassified", "Birch": "localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    /// Each candidate has an index row, so taking either would make its edge
    /// `localTypePlacement`.
    @Test("rule 13: two holders of L in two types, or two extensions of one range holding L, give it no owner")
    func disagreeingCandidates() {
        let apart: KeyValuePairs = ["Ash": 1...4, "Birch": 5...8]
        let holders = Self.claimed(by: apart, leaves: [2...3, 6...7], records: Self.records(apart))
        let extensions = Self.extensionRecords(["Ash": 10...20, "Birch": 10...20])
        let twins = Self.claimed(by: apart, leaves: [12...14], records: Self.records(apart) + extensions)
        let alone = Self.claimed(by: apart, leaves: [12...14], records: Self.records(apart) + extensions.prefix(1))

        #expect(Self.indexKinds(holders) == ["Ash": "unclassified", "Birch": "unclassified"])
        #expect(Self.indexKinds(twins) == ["Ash": "unclassified", "Birch": "unclassified"])
        #expect(Self.indexKinds(alone) == ["Ash": "localTypePlacement", "Birch": "unclassified"])
        #expect([holders, twins, alone].allSatisfy(Self.matchesReference))
    }
}
