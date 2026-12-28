import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the generator of target lists draws (M7b PBT round 2): from
/// a fixed seed, a thousand lists reach each class `ModuleNamesPBT`
/// requires an exact number of times, and every list keeps the generator's
/// bounds. The counts hold under this engine's generator code.
@Suite("Module name list generator")
struct ModuleNameListGenTests {
    /// The draws each test makes.
    static let draws = 1_000
    /// The attempts allowed a draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// How many of the thousand lists reach each class.
    static let census: [String: Int] = [
        ModuleNameListGen.clash: 544,
        ModuleNameListGen.crowd: 373,
        ModuleNameListGen.twoClashes: 312,
        ModuleNameListGen.laterKeeper: 420,
        ModuleNameListGen.formKeeper: 313,
        ModuleNameListGen.formOrder: 198,
        ModuleNameListGen.crossed: 368,
        ModuleNameListGen.noClash: 330
    ]

    @Test("a thousand lists from the census seed reach each class an exact number of times")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let drawn = try ModuleNameListGen.drawn.run(using: &random, limit: Self.attempts)
            for label in ModuleNameListGen.labels(of: drawn) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
        #expect(Set(counts.keys) == Set(ModuleNameListGen.labels))
    }

    @Test("a list's names are apart as Strings, and its C99 names equal as Strings only when spelled alike")
    func bounds() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let targets = try ModuleNameListGen.drawn.run(using: &random, limit: Self.attempts).targets

            #expect(ModuleNameListGen.targetCount.contains(targets.count))
            // `Set` compares as `String` does, which takes two spellings
            // of one text as equal.
            #expect(Set(targets.map(\.name)).count == targets.count)
            #expect(Set(targets.map(\.c99name)).count == Set(targets.map { Array($0.c99name.unicodeScalars) }).count)
        }
    }
}
