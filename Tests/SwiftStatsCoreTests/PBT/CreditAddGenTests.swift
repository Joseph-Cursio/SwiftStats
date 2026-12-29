import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the generator of credited references draws (M7b PBT round 2):
/// from a fixed seed, a thousand draws reach each class
/// `TypeReferenceAttributionPBT` requires an exact number of times, and the
/// second order holds each reference once. The counts hold under this
/// engine's generator code.
@Suite("Reference credit generator")
struct CreditAddGenTests {
    /// The draws each test makes.
    static let draws = 1_000
    /// The attempts allowed a draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// How many of the thousand draws reach each class.
    static let census: [String: Int] = [
        CreditAddGen.noPlace: 172,
        CreditAddGen.somePlaces: 491,
        CreditAddGen.leastNotLast: 276,
        CreditAddGen.leastNotFirst: 287,
        CreditAddGen.smallerOffset: 197,
        CreditAddGen.formFile: 465,
        CreditAddGen.leastTwice: 134,
        CreditAddGen.aliasAndConditional: 336
    ]

    @Test("a thousand draws from the census seed reach each class an exact number of times")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            for label in CreditAddGen.labels(of: try CreditAddGen.drawn.run(using: &random, limit: Self.attempts)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
        #expect(Set(counts.keys) == Set(CreditAddGen.labels))
    }

    @Test("the second order holds each reference once, and is another order in most draws")
    func orders() throws {
        var random = Self.seeded
        var moved = 0
        for _ in 0..<Self.draws {
            let drawn = try CreditAddGen.drawn.run(using: &random, limit: Self.attempts)

            #expect(CreditAddGen.addCount.contains(drawn.adds.count))
            #expect(drawn.order.sorted() == Array(drawn.adds.indices))
            moved += drawn.order == Array(drawn.adds.indices) ? 0 : 1
        }

        #expect(moved > Self.draws / 2)
    }

    @Test("the least place is by code points of the file and then by offset, and not by form C")
    func leastPlace() {
        let places = [("Zf.swift", 0), ("Ze\u{301}.swift", 2), ("Ze\u{301}.swift", 1), ("Zg.swift", 0)]
        let adds = places.map { file, offset in
            CreditAddGen.Add(
                isAlias: false,
                isConditional: false,
                place: TypeReferenceAttribution.Place(file: file, offset: offset)
            )
        }

        #expect(CreditAddGen.isSame(CreditAddGen.least(of: adds), adds[2].place))
        #expect(CreditAddGen.least(of: []) == nil)
    }
}
