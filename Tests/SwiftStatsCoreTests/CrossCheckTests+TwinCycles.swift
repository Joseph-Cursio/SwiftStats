//
//  CrossCheckTests+TwinCycles.swift
//  SwiftStatsCoreTests
//
//  Cycles of one side that share every key (M7b, design §6.2, §6.2.5): two
//  functions each with a local `Pine` and a local `Quill` that name each
//  other, under an `#if` so that only the syntax side reads them, or two
//  types per key on the index side. Facts under one key are merged, so each
//  such pair of cycles is one cycle: one item, or one entry of another
//  item's `overlapping`.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// The local `Pine` and `Quill` of each of two functions, whose keys
    /// are the same.
    private static let twins = ["Core.first()", "Core.second()"].map { function in
        ["Pine", "Quill"].map { CrossCheckSamples.local("Core", $0, in: function) }
    }

    /// Facts whose syntax side has both functions' cycles.
    static func syntaxTwins() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        for pair in twins {
            pair.forEach { facts.addSyntax($0) }
            facts.syntaxEdges += [CrossCheckSamples.edge(pair[0], pair[1]), CrossCheckSamples.edge(pair[1], pair[0])]
            facts.syntaxCycles.append(pair)
        }
        return facts
    }

    /// Facts whose index cycle of the two keys and `Reed` overlaps both
    /// functions' cycles.
    static func overlappedTwins() -> CrossCheckFacts {
        let reed = CrossCheckSamples.nominal("Core", "Reed")
        var facts = syntaxTwins()
        facts.addSyntax(reed)
        addIndexCycle(1, to: &facts, with: [reed])
        return facts
    }

    /// Adds to `facts` an index cycle numbered `number` of the two keys and
    /// `others`, its types' USRs ending in the number.
    private static func addIndexCycle(
        _ number: Int,
        to facts: inout CrossCheckFacts,
        with others: [SyntaxTypeIdentity] = []
    ) {
        facts.indexTypes += (twins[0] + others).map { type in
            CrossCheckSamples.indexType(type, usr: "s:\(type.typePath)\(number)", cycle: number)
        }
    }

    /// How many types or USRs hold the first member of each cycle item,
    /// after expecting the property tests' models of §6.2 and §6.3 to give
    /// the same items.
    private static func sharedBy(_ facts: CrossCheckFacts) -> [Int?] {
        let block = CrossCheck.make(facts)
        let reference = CrossCheckFactsGen.reference(facts)
        let fields = CrossCheckFieldsModel.tally(CrossCheckFieldsModel.items(of: reference))

        #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: reference), block))
        #expect(CrossCheckPBT.checkModel(reference, block))
        #expect(CrossCheckFieldsModel.tally(CrossCheckFieldsModel.items(of: block)) == fields)
        var found: [Int?] = []
        for case .cycle(let cycle, _) in block.items.map(\.detail) {
            found.append(cycle.members.first?.sharedBy)
        }
        return found
    }

    @Test("two syntax cycles with the same keys are one item, its members shared by two types")
    func syntaxTwinCycles() {
        let facts = Self.syntaxTwins()

        #expect(Self.cycles(facts) == ["syntax noIndexValue Pine,Quill overlapping []"])
        #expect(Self.sharedBy(facts) == [2])
    }

    @Test("two index cycles with the same keys are one item, its members shared by two USRs")
    func indexTwinCycles() {
        var facts = CrossCheckSamples.facts()
        Self.addIndexCycle(1, to: &facts)
        Self.addIndexCycle(2, to: &facts)

        #expect(Self.cycles(facts) == ["index noSyntaxValue Pine,Quill overlapping []"])
        #expect(Self.sharedBy(facts) == [2])
    }

    @Test("two syntax cycles with the same keys are listed once beside the index cycle that overlaps them")
    func overlappedTwinCycles() {
        let facts = Self.overlappedTwins()

        #expect(Self.cycles(facts) == [
            #"index identityShared Pine,Quill,Reed overlapping ["Pine,Quill"]"#,
            #"syntax identityShared Pine,Quill overlapping ["Pine,Quill,Reed"]"#
        ])
        #expect(Self.sharedBy(facts) == [2, 2])
    }
}
