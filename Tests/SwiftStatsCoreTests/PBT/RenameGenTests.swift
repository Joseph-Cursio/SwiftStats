import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.12 draws (design §3, D14): each layout's body text and whether
/// it is one stripped line; the two versions of a file; and, from a fixed
/// seed, how often the renamed function's body reaches each class. The
/// counts hold under this engine's generator code and this standard
/// library; a change to either, or to a list or range in `RenameGen` or
/// `RenameCase`, redraws them.
@Suite("Rename generator")
struct RenameGenTests {
    /// The cases the meta-test draws: D14's thousand, since a case is
    /// built from text alone.
    static let draws = 1_000

    @Test("each layout lays the body out as named, and one stripped line is read from the text")
    func layouts() {
        let inline = RenameCase(picks: [0, 1], layout: .inline, place: .file, bystanders: 0)
        let three = RenameCase(picks: [0, 1], layout: .threeLines, place: .file, bystanders: 0)
        let lines = RenameCase(picks: [0, 1], layout: .perLine, place: .file, bystanders: 0)
        let spanning = RenameCase(picks: [2], layout: .threeLines, place: .file, bystanders: 0)

        #expect(inline.body == "{ print(1); _ = [2, 3].count }")
        #expect(three.body == "{\n    print(1); _ = [2, 3].count\n}")
        #expect(lines.body == "{\n    print(1)\n    _ = [2, 3].count\n}")
        #expect([inline, three, lines, spanning].map(\.isMultiLine) == [false, false, true, true])
    }

    @Test("the two versions differ in the function's name alone, after its bystanders")
    func versions() {
        let rename = RenameCase(picks: [3], layout: .inline, place: .staticMember, bystanders: 2)

        #expect(rename.oldSource == """
            func keep0() { _ = 100 }
            func keep1() { _ = 101 }
            enum Holder {
            static func original() { print("six") }
            }

            """)
        #expect(rename.newSource == rename.oldSource.replacingOccurrences(of: "original", with: "renamed"))
    }

    @Test("a thousand rename cases reach each class of P4.12 an exact number of times")
    func renameClasses() {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            for label in RenameGen.labels(of: RenameGen.cases.run(using: &random)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a body of one stripped line": 459,
            "a body of several stripped lines": 541,
            "layout: inline": 320,
            "layout: perLine": 341,
            "layout: threeLines": 339,
            "one stripped line over three lines": 279,
            "place: file": 250,
            "place: member": 228,
            "place: privateFile": 276,
            "place: staticMember": 246
        ])
    }
}
