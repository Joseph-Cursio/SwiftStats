import Foundation
import PropertyBased
import Testing

/// What the store generator draws (design D14): from a fixed seed, a
/// thousand store round-trip cases reach each class of P12.4's input an
/// exact number of times (each block saved and left out, a record left
/// out, records and lists in either order, Unicode killers saved, dated
/// apart or by the snapshot). The classes are read from the cases over the
/// Samples, never by saving. The counts hold under this engine's
/// generator code and this standard library; a change to either, to a
/// range in `StoreGen`, or to the Samples' mutants redraws them.
@Suite("Store generators")
struct StoreGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand store cases reach each class of the round trip an exact number of times")
    func caseClasses() throws {
        let base = try StoreSampleBase.make()
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try StoreGen.cases.run(using: &random, limit: Self.attempts)
            for label in StoreRoundTripPBT.labels(of: input, in: base) {
                counts[label, default: 0] += 1
            }

            #expect(StoreGen.mutantStrides.contains(input.mutantStride))
        }

        #expect(base.recordCount == StoreGen.recordCount)
        #expect(counts == [
            "Unicode killers saved": 480,
            "a record left out": 860,
            "build left out": 494,
            "build saved": 506,
            "coverage left out": 516,
            "coverage saved": 484,
            "dated apart": 501,
            "dated by the snapshot": 499,
            "deadCode left out": 495,
            "deadCode saved": 505,
            "history left out": 525,
            "history saved": 475,
            "index left out": 490,
            "index saved": 510,
            "lists in scan order": 528,
            "lists reversed": 472,
            "mutation left out": 520,
            "mutation saved": 480,
            "records in reverse scan order": 532,
            "records in scan order": 468,
            "rowFacts left out": 510,
            "rowFacts saved": 490
        ])
    }
}
