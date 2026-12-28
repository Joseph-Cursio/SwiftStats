//
//  TypeReferenceAttributionPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the credits' property, each calling its check: the
//  least place added last, and a reference without a place on either side
//  of one with a place. Then the meta-tests, which feed two planted
//  defects' credits to that check: the last reference's place kept, and a
//  conditional reference counted as an alias.
//

@testable import SwiftStatsCore
import Testing

/// The credits' named examples and planted defects.
extension TypeReferenceAttributionPBT {
    /// Three references whose least place is the last one's: its file is
    /// first by code points, though form C puts it last.
    static let leastLast = drawn([
        ("Zf.swift", 0),
        ("Zg.swift", 0),
        ("Ze\u{301}.swift", 1)
    ])

    /// Plain references at `places`, the first an alias and the last in an
    /// `#if`, and their reverse as the second order.
    static func drawn(_ places: [(file: String, offset: Int)?]) -> CreditAddGen.Drawn {
        let adds = places.enumerated().map { index, place in
            CreditAddGen.Add(
                isAlias: index == 0,
                isConditional: index == places.count - 1,
                place: place.map { TypeReferenceAttribution.Place(file: $0.file, offset: $0.offset) }
            )
        }
        return CreditAddGen.Drawn(adds: adds, order: adds.indices.reversed())
    }

    /// The credit of each order of `drawn`.
    static func credits(of drawn: CreditAddGen.Drawn) -> [TypeReferenceAttribution.Credit] {
        [drawn.adds, drawn.reordered].map { adds in
            var credit = TypeReferenceAttribution.Credit()
            for add in adds {
                credit.add(isAlias: add.isAlias, isConditional: add.isConditional, at: add.place)
            }
            return credit
        }
    }

    @Test("the least place is kept when it is added last, and when it is added first")
    func leastPlaceLast() {
        let credits = Self.credits(of: Self.leastLast)

        #expect(Self.checkCredits(credits, of: Self.leastLast))
        #expect(credits.map(\.first?.offset) == [1, 1])
        #expect(credits.map(\.aliases) == [1, 1])
    }

    @Test("a reference without a place counts, before and after one with a place, and leaves that place")
    func withoutPlace() {
        let drawn = Self.drawn([nil, ("Zg.swift", 1), nil])
        let credits = Self.credits(of: drawn)

        #expect(Self.checkCredits(credits, of: drawn))
        #expect(credits.map(\.references) == [3, 3])
        #expect(credits.map(\.first?.offset) == [1, 1])
        #expect(Self.credits(of: Self.drawn([nil])).map(\.first) == [nil, nil])
    }

    @Test("a planted defect's credits fail the credits' law: the last reference's place kept")
    func lastPlaceDefectDetected() {
        var planted = Self.credits(of: Self.leastLast)
        planted[0].first = Self.leastLast.adds.last?.place
        planted[1].first = Self.leastLast.reordered.last?.place

        PlantedDefect.expectDetected("the last reference's place kept", sourceLocation: #_sourceLocation) {
            Self.checkCredits(planted, of: Self.leastLast)
        }
    }

    @Test("a planted defect's credits fail the credits' law: a conditional reference counted as an alias")
    func conditionalAliasDefectDetected() {
        var planted = Self.credits(of: Self.leastLast)
        for index in planted.indices {
            planted[index].aliases = Self.leastLast.adds.count { $0.isAlias || $0.isConditional }
        }

        PlantedDefect.expectDetected("a conditional reference counted as an alias", sourceLocation: #_sourceLocation) {
            Self.checkCredits(planted, of: Self.leastLast)
        }
    }
}
