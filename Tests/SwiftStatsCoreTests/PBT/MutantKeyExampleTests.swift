@testable import SwiftStatsCore
import Testing

/// Examples beside P3.1 and P3.2 past design D9's two or three, moved out
/// of `MutantKeyPBT` so they keep running outside the property suites: a
/// key outside the domain P3.1 draws from, whose spelling is ambiguous,
/// and the generator's rule that keeps such operators out; and two keys
/// outside the domain P3.2 draws from, whose paths `String <` leaves
/// unordered, a product question awaiting the user.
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

    /// Swift's `String <` (Swift 6.4.2, macOS 27.2.1) isn't a strict weak
    /// order where one string begins another spelled otherwise:
    /// `"cafe\u{301}"` and `"caf\u{E9}s"` come neither before the other
    /// nor equal, though `"caf\u{E9}"`, equal to the first, comes before
    /// the second. `MutantKey.<` compares paths and operators with it, so
    /// three keys apart only in those paths break P3.2's laws, and a sort
    /// by key, such as `MutationResultsReader`'s of a results file's
    /// mutants, may leave such keys in no fixed order. P3.2's generator
    /// ends every path and operator in a NUL so it never draws this case
    /// (`MutantKeyGen.prefixFree(_:fallback:)`). The options: compare
    /// paths and operators by their UTF-8 bytes, as `findingOrder` does
    /// since the decision of 2026-12-03 (then `==` must follow, or two
    /// spellings of one path become equal yet ordered), or by their NFC
    /// scalars, which keeps `==` as it is; or leave it, since
    /// SwiftMutator writes a path one way and two real paths seldom begin
    /// one another respelled.
    @Test("""
        keys apart only in a path, a respelled one beginning the other, break P3.2's laws: String's < orders \
        neither (a decision awaited)
        """)
    func respelledPrefixUnordered() {
        let decomposed = MutantKey(path: "cafe\u{301}", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let composed = MutantKey(path: "caf\u{E9}", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let longer = MutantKey(path: "caf\u{E9}s", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let keys = [decomposed, composed, longer]
        let before = keys.map { lhs in keys.map { rhs in lhs < rhs } }

        #expect(decomposed == composed && composed < longer)
        withKnownIssue("Awaiting a decision: String's < leaves a respelled path beginning another unordered") {
            #expect(decomposed < longer)
            #expect(MutantKeyPBT.checkOrder(keys, before: before))
        }
    }
}
