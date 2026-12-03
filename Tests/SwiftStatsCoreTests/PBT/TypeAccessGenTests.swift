import PropertyBased
import Testing

/// What the type path generator draws (design D14): from a fixed seed, a
/// thousand paths reach each class `TypeAccessPBT`'s property depends on
/// an exact number of times (a generic, a `->` inside an argument, a
/// nested generic, a generic on a component that isn't the last). The
/// counts hold under this engine's generator code and this standard
/// library; a change to either, or to a list or rate in `GenericPathGen`,
/// redraws them.
@Suite("Type path generator")
struct TypeAccessGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: the generator never rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand type paths reach each class of the unspecialised path's property an exact number of times")
    func pathClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try GenericPathGen.paths.run(using: &random, limit: Self.attempts)
            for label in TypeAccessPBT.labels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a -> inside an argument": 597,
            "a generic": 714,
            "a generic on a component that is not last": 418,
            "a nested generic": 408
        ])
    }
}
