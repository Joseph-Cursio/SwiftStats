//
//  BuilderJoinModelTests+Cycles.swift
//  SwiftStatsCoreTests
//
//  `BuilderJoinModel`'s cycles, by hand: which members stay, which cycles
//  stay, and how they are numbered.
//

@testable import SwiftStatsCore
import Testing

extension BuilderJoinModelTests {
    /// The edges of a ring through `types`, each to the next.
    private static func ring(_ types: [BuilderJoinModel.ModuleType]) -> [BuilderJoinModel.DrawnEdge] {
        zip(types, types.dropFirst() + types.prefix(1)).map(edge)
    }

    /// The edges of a ring through the types at `paths`.
    private static func ring(_ paths: String...) -> [BuilderJoinModel.DrawnEdge] {
        ring(paths.map(type))
    }

    /// Each cycle as `<number>: <members>`.
    private static func listed(_ model: BuilderJoinModel) -> [String] {
        model.cycles.map { cycle in
            "\(cycle.number): " + cycle.members.map(\.typePath).joined(separator: " ")
        }
    }

    @Test("Cycles are numbered largest first, then by first member, and each type has its cycle's number")
    func numbering() {
        // The rings begin away from their first member in identity order.
        let model = Self.model(
            omitted: [],
            split: [],
            edges: Self.ring("Bb.Inner", "Bb") + Self.ring("String", "Book", "Dd") + Self.ring("Cc", "Aa"),
            references: []
        )
        #expect(Self.listed(model) == ["1: Book Dd String", "2: Aa Cc", "3: Bb Bb.Inner"])
        let numbers = model.types.map { "\($0.identity.typePath) \($0.cycle ?? 0)" }
        #expect(numbers == ["Aa 2", "Bb 3", "Bb.Inner 3", "Book 1", "Cc 2", "Dd 1", "String 1"])
    }

    @Test("A cycle of three that loses a member is numbered by the two that stay")
    func numberedAfterLoss() {
        let edges = Self.ring("Book", "Cc", "Dd") + Self.ring("Aa", "Bb")
        #expect(Self.listed(Self.model(
            omitted: [],
            split: [],
            edges: edges,
            references: []
        )) == ["1: Book Cc Dd", "2: Aa Bb"])
        #expect(Self.listed(Self.model(
            omitted: [.ddEnum],
            split: [],
            edges: edges,
            references: []
        )) == ["1: Aa Bb", "2: Book Cc"])
    }

    @Test("A cycle with one stored member isn't kept")
    func oneMember() {
        let model = Self.model(
            omitted: [.ccClass],
            split: [],
            edges: Self.ring("Aa", "Cc") + Self.ring("Bb", "Dd"),
            references: []
        )
        #expect(Self.listed(model) == ["1: Bb Dd"])
        #expect(model.types.first { $0.identity.typePath == "Aa" }?.cycle == nil)
    }

    @Test("A cycle through a type that isn't stored keeps its others, which the stored edges no longer close")
    func throughUnstored() {
        let model = Self.model(omitted: [.ccClass], split: [], edges: Self.ring("Aa", "Bb", "Cc"), references: [])
        #expect(Self.listed(model) == ["1: Aa Bb"])
        #expect(model.edges.map(\.source.typePath) == ["Aa"])
    }

    @Test("The halves of a split Book are one member of a cycle at most")
    func splitMembers() {
        let halves = [Self.half(Sample.one), Self.half(Sample.two)]
        let alone = Self.model(omitted: [], split: [Sample.one, Sample.two], edges: Self.ring(halves), references: [])
        #expect(Self.listed(alone).isEmpty)
        let joined = Self.model(
            omitted: [],
            split: [Sample.two, Sample.one],
            edges: Self.ring(halves + [Self.type("Aa")]),
            references: []
        )
        #expect(Self.listed(joined) == ["1: Aa Book"])
        // Aa's cycle is with the second half, so Aa is its one member.
        let second = Self.model(
            omitted: [],
            split: [Sample.one, Sample.two],
            edges: Self.ring([Self.half(Sample.two), Self.type("Aa")]),
            references: []
        )
        #expect(Self.listed(second).isEmpty)
    }

    @Test("An edge from a type to itself is no cycle")
    func selfEdge() {
        let model = Self.model(omitted: [], split: [], edges: Self.ring("Aa"), references: [])
        #expect(model.edges.count == 1)
        #expect(model.cycles.isEmpty)
    }
}
