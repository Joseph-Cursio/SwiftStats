import PropertyBased
import Testing

/// What the families generator draws (design D14): from a fixed seed, a
/// thousand snapshots reach each class the families property depends on
/// an exact number of times (an orphan, a function nested in an accessor,
/// rows in several files, three or more families, a family of three or
/// more members, a property split across files). The counts hold under
/// this engine's generator code and this standard library; a change to
/// either, or to a list or rate in `FamilyGen`, redraws them.
@Suite("Family generator")
struct FamilyGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: the generator never rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand snapshots reach each class of the families property an exact number of times")
    func snapshotClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try FamilyGen.snapshots.run(using: &random, limit: Self.attempts)
            for label in FunctionIdentityPBT.familyLabels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a family of three or more members": 950,
            "a function nested in an accessor": 432,
            "a property split across files": 352,
            "an orphan": 620,
            "rows in several files": 872,
            "three or more families": 896
        ])
    }
}
