//
//  CrossCheckPBT+SubsetExamples.swift
//  SwiftStatsCoreTests
//
//  `fixtureSubsetsStayClassified`'s named examples (M7b, design §9.4),
//  each calling its checks: a fixed drop that breaks a stored cycle and
//  takes the local placement `Locals → Ledger` with its source; a drop of
//  the local `Collector`s alone, which leaves exactly that edge and its
//  referrer unclassified; a drop of every key of one
//  target; and the subsets' index cycles numbered by size and then first
//  member whatever order a set gives them in, which reproduces the stored
//  numbers when nothing is dropped.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// How many cycles of one size the numbering example draws, so that a
    /// set's order matches theirs by chance once in `8!` processes.
    static let tiedCycles = 8

    /// A nominal key of target `M` named `name`.
    static func nominalKey(_ name: String) -> CrossCheckKey {
        CrossCheckKey(module: "M", typePath: name, typeFile: "", kindClass: .nominal)
    }

    @Test("dropping a stored cycle's first member and the local placement's source keeps every item in §9.1's table")
    func cycleAndPlacementDropExample() async throws {
        let facts = try await Self.fixtureFacts()
        let keys = Self.keys(facts)
        let placed = CrossCheckTests.localPlacements[0].key
        let source = try #require(keys.first { FixtureSubset.parts($0) == Array(placed.prefix(placed.count / 2)) })
        let stored = Self.storedCycles(facts)
        let firsts = stored.syntax.union(stored.index)
            .filter { $0.contains(source) == false }
            .compactMap { $0.min(by: FixtureSubset.precedes) }
        let member = try #require(firsts.min(by: FixtureSubset.precedes))
        let dropped: Set = [source, member]
        let kept = Self.subset(facts, dropping: dropped)
        let block = CrossCheck.make(kept)

        #expect(Self.subsetLabels(facts, dropped: dropped) == [Self.brokenCycle])
        #expect(Self.checkAligned(facts, kept: kept, dropped: dropped))
        #expect(Self.checkClassified(block, localsDropped: false))
        #expect(block.items.contains { $0.kind == .unclassified } == false)
        #expect(block.items.contains { $0.kind == .localTypePlacement } == false)
    }

    @Test("""
        dropping only the local Collectors leaves Locals → Ledger and its referrer unclassified, every other item \
        classified
        """)
    func localsDropExample() async throws {
        let facts = try await Self.fixtureFacts()
        let dropped = Self.localKeys(facts)
        let block = CrossCheck.make(Self.subset(facts, dropping: dropped))
        let unexplained = CrossCheckTests.localPlacements.map { listing in
            CrossCheckListing(family: listing.family, side: listing.side, kind: "unclassified", key: listing.key)
        }

        #expect(dropped.map(FixtureSubset.parts) == [["CouplingCore", "Collector", "", "nominal"]])
        #expect(Self.subsetLabels(facts, dropped: dropped) == [Self.localsDropped])
        #expect(block.items.filter { $0.kind == .unclassified }.map(CrossCheckListing.init) == unexplained)
        #expect(Self.checkClassified(block, localsDropped: true))
        PlantedDefect.expectDetected("the local types dropped, read as kept", sourceLocation: #_sourceLocation) {
            Self.checkClassified(block, localsDropped: false)
        }
    }

    @Test("dropping every key of the first target keeps the sides aligned and every item in §9.1's table")
    func targetDropExample() async throws {
        let facts = try await Self.fixtureFacts()
        let keys = Self.keys(facts)
        let first = try #require(keys.min(by: FixtureSubset.precedes))
        let dropped = keys.filter { $0.module == first.module }
        let kept = Self.subset(facts, dropping: dropped)
        let block = CrossCheck.make(kept)

        #expect(dropped.count < keys.count)
        #expect(Self.checkAligned(facts, kept: kept, dropped: dropped))
        #expect(Self.checkClassified(block, localsDropped: false))
        #expect(block.items.isEmpty == false)
    }

    @Test("a subset's index cycles number by size, then first member, whatever order a set gives them in")
    func cycleNumberingExample() {
        let tied = (0..<Self.tiedCycles).map { Set([Self.nominalKey("T\($0)b"), Self.nominalKey("T\($0)a")]) }
        let longest: Set = [Self.nominalKey("Zc"), Self.nominalKey("Zb"), Self.nominalKey("Za")]
        let numbers = Self.cycleNumbers(Set(tied + [longest]))
        let expected = (0..<Self.tiedCycles).map { Int?($0 + 2) }

        #expect(numbers[Self.nominalKey("Zb")] == 1)
        #expect((0..<Self.tiedCycles).map { numbers[Self.nominalKey("T\($0)a")] } == expected)
        #expect((0..<Self.tiedCycles).map { numbers[Self.nominalKey("T\($0)b")] } == expected)
    }

    @Test("dropping nothing numbers the fixture's index cycles as the scan stored them")
    func storedNumbersExample() async throws {
        let facts = try await Self.fixtureFacts()
        let whole = Self.subset(facts, dropping: [])

        #expect(whole.indexTypes.map(\.cycle) == facts.indexTypes.map(\.cycle))
        #expect(facts.indexTypes.contains { $0.cycle != nil })
    }
}
