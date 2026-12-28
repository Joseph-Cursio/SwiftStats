//
//  CrossCheckTests+Conditional.swift
//  SwiftStatsCoreTests
//
//  Syntax-only edges whose references are inside an `#if` (issue 147, M7b
//  design erratum E15).
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    @Test("an edge no other rule explains is buildConfiguration when all its references are inside an #if (E15)")
    func referencesUnderIfConfig() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let counts: KeyValuePairs = ["All": [2, 2], "None": [0, 0], "Some": [2, 1], "Uncounted": [1]]
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        for (name, count) in counts {
            let source = CrossCheckSamples.nominal("Core", name)
            facts.addBoth(source)
            facts.syntaxEdges.append(CrossCheckFacts.SyntaxEdge(
                source: source,
                target: ledger,
                kinds: ["body"],
                targetClass: "concrete",
                aliasOnly: false,
                references: count[0],
                conditionalReferences: count.dropFirst().first,
                file: nil,
                line: nil
            ))
        }

        #expect(Self.listings(facts, in: .edges).map(\.kind) == [
            "buildConfiguration", "unclassified", "unclassified", "unclassified"
        ])
        #expect(Self.listings(facts, in: .referrers).map(\.kind) == [
            "buildConfiguration", "unclassified", "unclassified", "unclassified"
        ])
        #expect(Self.matchesReference(facts))
    }

    /// Two functions each have a local `Draft`, one key, and the index has
    /// neither. Rule 1 comes before `identityShared` and asks each of them.
    @Test("a key two types share is buildConfiguration when either is under an #if", arguments: [0, 1])
    func sharedKeyUnderIfConfig(_ conditional: Int) {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let drafts = ["Core.first()", "Core.second()"].map { CrossCheckSamples.local("Core", "Draft", in: $0) }
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.syntaxEdges = [CrossCheckSamples.edge(drafts[0], ledger)]
        for (place, draft) in drafts.enumerated() {
            let line = 1 + place
            facts.syntaxTypes.append(Self.placed(draft, file: "Drafts.swift", line: line))
            facts.typeRecords.append(
                CrossCheckSamples.record(
                    of: draft, file: "Drafts.swift", lines: line...line, ifConfig: place == conditional
                )
            )
        }

        #expect(Self.listings(facts, in: .edges).map(\.kind) == ["buildConfiguration"])
        #expect(Self.matchesReference(facts))
    }

    /// Two of a scan's edges can be one here: their sources differ only in
    /// what the index can't tell apart.
    @Test("edges listed as one are buildConfiguration only when each is (E15)", arguments: [
        ([1, 1], "buildConfiguration"), ([1, 0], "unclassified"), ([0, 1], "unclassified")
    ])
    func mergedReferencesUnderIfConfig(_ counts: [Int], _ kind: String) {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let archive = CrossCheckSamples.nominal("Core", "Archive")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(archive)
        facts.syntaxEdges = counts.map { count in
            CrossCheckFacts.SyntaxEdge(
                source: archive,
                target: ledger,
                kinds: ["body"],
                targetClass: "concrete",
                aliasOnly: false,
                references: 1,
                conditionalReferences: count,
                file: nil,
                line: nil
            )
        }

        #expect(Self.listings(facts, in: .edges).map(\.kind) == [kind])
        #expect(Self.matchesReference(facts))
    }

    @Test("another rule's kind stands on an edge whose references are inside an #if (E15)")
    func otherRulesBeforeReferencesUnderIfConfig() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let archive = CrossCheckSamples.nominal("Core", "Archive")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(archive)
        facts.syntaxEdges = [
            CrossCheckFacts.SyntaxEdge(
                source: archive,
                target: ledger,
                kinds: ["typealias"],
                targetClass: "concrete",
                aliasOnly: false,
                references: 1,
                conditionalReferences: 1,
                file: nil,
                line: nil
            )
        ]

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("syntax", .typealiasExpansion, archive, ledger)
        ])
        #expect(Self.matchesReference(facts))
    }
}
