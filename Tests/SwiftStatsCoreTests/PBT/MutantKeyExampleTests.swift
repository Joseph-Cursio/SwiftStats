@testable import SwiftStatsCore
import Testing

/// An example beside P3.1 past design D9's two or three, moved out of
/// `MutantKeyPBT` so it keeps running outside the property suites: a key
/// outside the domain P3.1 draws from, whose spelling is ambiguous, and
/// the generator's rule that keeps such operators out.
@Suite("Mutant keys: more examples")
struct MutantKeyExampleTests {
    @Test("""
        outside the domain, an operator ending in ")" after a path holding " (#" spells ambiguously and reads as \
        no key, and the generator never draws such an operator
        """)
    func ambiguousSpelling() {
        let key = MutantKey(path: "a (#5", operatorID: "x)", line: 1, column: 2, occurrence: 0)

        #expect(key.description == "a (#5:1:2 x)")
        #expect(MutantKey(spelled: key.description) == nil)
        #expect(MutantKeyGen.admissible("x)") == "x)_")
        #expect(MutantKeyGen.admissible("a b") == "a_b")
    }
}
