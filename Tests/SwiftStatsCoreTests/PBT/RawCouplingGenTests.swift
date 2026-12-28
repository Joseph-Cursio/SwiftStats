import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the raw coupling generator draws (test design D14): from a fixed
/// seed, a thousand records reach each class of the design's table an exact
/// number of times, and each draw's numbers and lists tell their places
/// apart. The counts hold under this engine's generator code; a change to a
/// rate or a pool in `RawCouplingGen` redraws them.
@Suite("Raw coupling generator")
struct RawCouplingGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The thousand draws.
    private static func drawn() throws -> [RawCouplingCase] {
        var random = seeded
        return try (0..<draws).map { _ in try RawCouplingGen.drawn.run(using: &random, limit: attempts) }
    }

    @Test("a thousand records reach each class of the table an exact number of times")
    func census() throws {
        var counts: [String: Int] = [:]
        for drawn in try Self.drawn() {
            for label in RawCouplingGen.labels(of: drawn) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a computed record": 233,
            "a fan-out given and not kept": 213,
            "a kept record without one of its values": 240,
            "a pair equal in form C in a kept list": 282,
            "a receiver kind left out": 292,
            "a record the module pass left out": 255,
            "a record with no coupling for its kind": 261,
            "an unknown receiver kind": 912,
            "an unknown receiver kind with a count of 0": 668,
            "an unknown status": 251,
            "unknown receiver kinds that form C orders otherwise": 150
        ])
    }

    @Test("no two numbers of one value, and no two of the five lists, are the same")
    func placesAreToldApart() throws {
        for drawn in try Self.drawn() {
            let known = drawn.receivers.filter { RawCouplingGen.kinds.contains($0.kind) }.map(\.count)
            let totals = drawn.totals.map { [$0.headline, $0.implicitMember, $0.chained, $0.baseNames, $0.macros] }
            let numbers = known + (totals ?? [])
            let parameters = drawn.parameters?.numbers ?? []
            let lists = (drawn.lists?.names ?? []).map { $0.map { Array($0.unicodeScalars) } }

            #expect(Set(numbers).count == numbers.count)
            #expect(numbers.contains(0) == false)
            #expect(Set(parameters).count == parameters.count)
            #expect(Set(lists).count == lists.count)
            #expect(lists.allSatisfy { Set($0).count == $0.count })
            #expect(Set(drawn.receivers.map(\.kind)).count == drawn.receivers.count)
        }
    }

    @Test("SwiftCodeMetrics' values hold what was drawn, and only the kinds it has")
    func valuesAreFilled() throws {
        let base = try RawCouplingCase.Base()
        for drawn in try Self.drawn() {
            let values = base.filled(by: drawn)
            let kept = values.fanOut?.byReceiver.reduce(into: [:]) { $0[$1.key.rawValue] = $1.value }
            let known = drawn.receiverCounts.filter { RawCouplingGen.kinds.contains($0.key) }

            #expect((values.fanOut == nil) == (drawn.totals == nil))
            #expect(kept == nil || kept == known)
            #expect(values.parameters?.parameterCount == drawn.parameters?.numbers.first)
            #expect(values.parameters?.escapingClosureParameterCount == drawn.parameters?.numbers.last)
            #expect(values.common?.globals.count == drawn.lists?.names.first?.count)
            #expect(values.common?.singletons.count == drawn.lists?.names.last?.count)
        }
    }
}
