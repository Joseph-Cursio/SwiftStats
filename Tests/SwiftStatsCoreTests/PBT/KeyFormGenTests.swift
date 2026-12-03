import PropertyBased
import Testing

/// What the key form generator draws (design D14): from a fixed seed, a
/// thousand keys reach each class the key form property depends on an
/// exact number of times (a part naming the file, none, a decoy part, a
/// location after a decoy, a part naming the file in a nested segment, a
/// segment naming the file twice). The counts hold under this engine's
/// generator code and this standard library; a change to either, or to a
/// list or rate in `KeyFormGen`, redraws them.
@Suite("Key form generator")
struct KeyFormGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: the generator never rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand keys reach each class of the key form property an exact number of times")
    func keyClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try KeyFormGen.keys.run(using: &random, limit: Self.attempts)
            for label in FunctionIdentityPBT.keyFormLabels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a decoy part": 502,
            "a location after a decoy": 380,
            "a part naming the file": 564,
            "a part naming the file in a nested segment": 373,
            "a segment naming the file twice": 91,
            "no part naming the file": 436
        ])
    }
}
