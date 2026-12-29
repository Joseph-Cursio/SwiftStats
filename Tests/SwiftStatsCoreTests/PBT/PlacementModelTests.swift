//
//  PlacementModelTests.swift
//  SwiftStatsCoreTests
//
//  `PlacementModel` on owners worked by hand from section 2.2 of the M7b
//  design. Each child's counts are its own, so the child a subscript's
//  counts came from shows. Its author had not read the product's placement.
//

@testable import SwiftStatsCore
import Testing

/// The placement's reference on owners worked by hand.
@Suite("Placement model")
struct PlacementModelTests {
    /// The place of the owner a test looks at.
    private static let place = 3

    /// Counts told apart by `defaulted`.
    private static func counts(_ defaulted: Int) -> ParameterKinds {
        ParameterKinds(defaulted: defaulted, variadic: 0, inOut: 0, closure: 0, escapingClosure: 0)
    }

    /// An accessor that carries the counts `defaulted` tells.
    private static func carrier(line: Int, column: Int, defaulted: Int) -> PlacementModel.Child {
        PlacementModel.Child(
            isAccessor: true,
            line: line,
            column: column,
            isJoined: true,
            isAnalysed: true,
            parameters: counts(defaulted)
        )
    }

    /// A subscript at `place` with no record of its own.
    private static func lookup(_ children: [PlacementModel.Child]) -> PlacementModel.Owner {
        PlacementModel.Owner(place: place, kind: .subscript, isJoined: false, children: children)
    }

    /// The coupling a subscript placed with the counts `defaulted` tells has.
    private static func placed(_ defaulted: Int) -> FunctionCoupling {
        FunctionCoupling(status: .placed, fanOut: nil, parameters: counts(defaulted), common: nil)
    }

    @Test("Of two carriers in reverse order the first in source order gives its counts")
    func reverseOrderedCarriers() {
        let late = Self.carrier(line: 9, column: 1, defaulted: 1)
        let early = Self.carrier(line: 8, column: 5, defaulted: 2)
        #expect(PlacementModel.placements(of: [Self.lookup([late, early])]) == [Self.place: Self.placed(2)])
        #expect(PlacementModel.placements(of: [Self.lookup([early, late])]) == [Self.place: Self.placed(2)])
    }

    @Test("On one line the column decides, as a number")
    func columnDecidesOnOneLine() {
        let late = Self.carrier(line: 8, column: 10, defaulted: 1)
        let early = Self.carrier(line: 8, column: 9, defaulted: 2)
        #expect(PlacementModel.placements(of: [Self.lookup([late, early])]) == [Self.place: Self.placed(2)])
    }

    @Test("A first child that carries nothing is passed over", arguments: [
        PlacementModel.Child(
            isAccessor: true, line: 1, column: 1, isJoined: true, isAnalysed: true, parameters: nil
        ),
        PlacementModel.Child(
            isAccessor: true, line: 1, column: 1, isJoined: false, isAnalysed: true, parameters: counts(1)
        ),
        PlacementModel.Child(
            isAccessor: true, line: 1, column: 1, isJoined: true, isAnalysed: false, parameters: counts(1)
        ),
        PlacementModel.Child(
            isAccessor: false, line: 1, column: 1, isJoined: true, isAnalysed: true, parameters: counts(1)
        )
    ])
    func nonCarrierIsPassedOver(first: PlacementModel.Child) {
        let second = Self.carrier(line: 2, column: 1, defaulted: 2)
        #expect(PlacementModel.placements(of: [Self.lookup([first, second])]) == [Self.place: Self.placed(2)])
        #expect(PlacementModel.placements(of: [Self.lookup([first])]).isEmpty)
    }

    @Test("Counts that are all 0 are counts")
    func zeroCountsAreCarried() {
        let first = Self.carrier(line: 1, column: 1, defaulted: 0)
        let second = Self.carrier(line: 2, column: 1, defaulted: 2)
        #expect(PlacementModel.placements(of: [Self.lookup([first, second])]) == [Self.place: Self.placed(0)])
    }

    @Test("An owner that isn't a subscript is never placed", arguments: [
        PlacementModel.OwnerKind.function, .initializer
    ])
    func otherOwnersAreNotPlaced(kind: PlacementModel.OwnerKind) {
        let child = Self.carrier(line: 1, column: 1, defaulted: 1)
        let owner = PlacementModel.Owner(place: Self.place, kind: kind, isJoined: false, children: [child])
        #expect(PlacementModel.placements(of: [owner]).isEmpty)
    }

    @Test("A subscript with a record of its own is not placed")
    func joinedSubscriptIsNotPlaced() {
        let child = Self.carrier(line: 1, column: 1, defaulted: 1)
        let owner = PlacementModel.Owner(place: Self.place, kind: .subscript, isJoined: true, children: [child])
        #expect(PlacementModel.placements(of: [owner]).isEmpty)
    }

    @Test("Each subscript gets its own accessors' counts, by its place")
    func ownersAreKeptApart() {
        let first = PlacementModel.Owner(
            place: 0,
            kind: .subscript,
            isJoined: false,
            children: [Self.carrier(line: 5, column: 1, defaulted: 1)]
        )
        let second = Self.lookup([Self.carrier(line: 2, column: 1, defaulted: 2)])
        let childless = PlacementModel.Owner(place: 1, kind: .subscript, isJoined: false, children: [])
        let wanted = [0: Self.placed(1), Self.place: Self.placed(2)]
        #expect(PlacementModel.placements(of: [first, childless, second]) == wanted)
    }

    @Test("Of two carriers at one position the one listed first gives its counts")
    func tieGoesToTheFirstListed() {
        let first = Self.carrier(line: 1, column: 1, defaulted: 1)
        let second = Self.carrier(line: 1, column: 1, defaulted: 2)
        #expect(PlacementModel.placements(of: [Self.lookup([first, second])]) == [Self.place: Self.placed(1)])
    }
}
