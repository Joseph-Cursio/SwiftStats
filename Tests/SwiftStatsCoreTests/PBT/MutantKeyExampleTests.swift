@testable import SwiftStatsCore
import Testing

/// Examples beside P3.1 and P3.2 past design D9's two or three, moved out
/// of `MutantKeyPBT` so they keep running outside the property suites: a
/// key outside the domain P3.1 draws from, whose spelling is ambiguous,
/// and the generator's rule that keeps such operators out; and keys whose
/// paths or operators begin one another respelled, which `String <` leaves
/// unordered, ordered in NFC by bytes as decided on 2026-12-04, in a
/// report too.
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
    /// the second. So `MutantKey.<` compares paths and operators in NFC, by
    /// their bytes (decided 2026-12-04), and keys apart only in such a path
    /// or operator are strictly ordered, the shorter text first, while the
    /// two spellings of one text stay equal.
    @Test("""
        keys apart only in a path or an operator, a respelled one beginning the other, are strictly ordered, the \
        shorter first, and the two spellings stay equal
        """)
    func respelledPrefixOrdered() {
        let decomposed = MutantKey(path: "cafe\u{301}", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let composed = MutantKey(path: "caf\u{E9}", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let longer = MutantKey(path: "caf\u{E9}s", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let operators = ["Swape\u{301}", "Swap\u{E9}", "Swap\u{E9}s"].map { operatorID in
            MutantKey(path: "a.swift", operatorID: operatorID, line: 1, column: 1, occurrence: 0)
        }

        for keys in [[decomposed, composed, longer], operators] {
            let before = keys.map { lhs in keys.map { rhs in lhs < rhs } }

            #expect(MutantKeyPBT.checkOrder(keys, before: before))
            #expect(keys[0] == keys[1] && (keys[0] < keys[1]) == false && (keys[1] < keys[0]) == false)
            #expect(keys[0] < keys[2] && keys[1] < keys[2])
            #expect((keys[2] < keys[0]) == false && (keys[2] < keys[1]) == false)
        }
    }

    /// Three different keys: a decomposed path at line 1, the same path
    /// composed at line 2, and the composed one lengthened at line 1. The
    /// first and last are the pair `String <` leaves unordered.
    @Test("""
        a report lists mutants whose paths begin one another respelled in one order, whatever order they came in
        """)
    func respelledPrefixReportOrder() {
        let planted = MutationSignalHarness.Planted(verdict: .killed)
        let placed = [("cafe\u{301}", 1), ("caf\u{E9}", 2), ("caf\u{E9}s", 1)]
        let mutants = placed.map { path, line in
            MutationSignalHarness.mutant(planted, path: path, line: line, column: 1, owner: "f()")
        }
        let listed = placed.map { path, line in "\(path.unicodeScalars.map(\.value)) line \(line)" }
        let indices = Array(mutants.indices)
        let orders = indices.flatMap { first in
            indices.filter { $0 != first }.map { second in [first, second, 3 - first - second] }
        }

        for order in orders {
            let report = MutationReport(
                collectedAt: "2026-12-04T09:00:00.000Z",
                complete: true,
                listsNotCovered: true,
                mode: .full,
                base: nil,
                files: [],
                runs: [],
                suspectTests: [],
                mutants: order.map { mutants[$0] }
            )

            let paths = report.mutants.map { "\($0.path.unicodeScalars.map(\.value)) line \($0.line)" }

            #expect(paths == listed, "given in the order \(order)")
        }
    }
}
