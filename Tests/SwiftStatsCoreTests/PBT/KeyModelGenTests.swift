import PropertyBased
import Testing

/// What the key model generator draws (design D14): from a fixed seed, a
/// thousand snippets reach each class the key model property depends on
/// an exact number of times (a `where` clause on each kind of member and
/// on an extension, a trailing comma ending each, a private or
/// fileprivate extension, a private type, an extension of an internal
/// type with no file scope, a subscript parameter with two names, an
/// extension of `Outer.T`, and one with no file scope, beside local types
/// named `T`). The counts hold under this engine's generator
/// code and this standard library; a change to either, or to a list or
/// rate in `KeyModelGen`, redraws them.
@Suite("Key model generator")
struct KeyModelGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: the generator never rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand snippets reach each class of the key model property an exact number of times")
    func snippetClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try KeyModelGen.snippets.run(using: &random, limit: Self.attempts)
            for label in FunctionIdentityPBT.keyModelLabels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a private or fileprivate extension": 249,
            "a private type": 502,
            "a subscript parameter with two names": 183,
            "a trailing comma ending the where clause of a function": 156,
            "a trailing comma ending the where clause of a subscript": 138,
            "a trailing comma ending the where clause of an extension": 133,
            "a trailing comma ending the where clause of an initialiser": 176,
            "a where clause on a function": 295,
            "a where clause on a subscript": 273,
            "a where clause on an extension": 255,
            "a where clause on an initialiser": 317,
            "an extension of Outer.T": 240,
            "an extension of an internal type, not file-scoped": 133,
            "an internal Outer.T extended, beside a local T in a private extension": 61
        ])
    }
}
