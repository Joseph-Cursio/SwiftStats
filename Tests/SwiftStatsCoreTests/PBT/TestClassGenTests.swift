import PropertyBased
import Testing

/// What the test case class generator draws (design D14): from a fixed
/// seed, a thousand test targets reach each class the test case class
/// property depends on an exact number of times (a test case class, a
/// class that isn't one, a name shared with different superclasses, a
/// chain through an intermediate base, a cycle, a qualified
/// `XCTest.XCTestCase`). The counts hold under this engine's generator
/// code and this standard library; a change to either, or to a list in
/// `TestClassGen`, redraws them.
@Suite("Test case class generator")
struct TestClassGenTests {
    /// The draws the meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: the generator never rejects a value.
    static let attempts = 1
    /// The fixed seed the meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand test targets reach each class of the test case class property an exact number of times")
    func targetClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try TestClassGen.targets.run(using: &random, limit: Self.attempts)
            for label in FunctionIdentityPBT.testClassLabels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a chain through an intermediate base": 269,
            "a class that is not one": 663,
            "a cycle": 542,
            "a name shared with different superclasses": 669,
            "a qualified XCTest.XCTestCase": 446,
            "a test case class": 688
        ])
    }
}
