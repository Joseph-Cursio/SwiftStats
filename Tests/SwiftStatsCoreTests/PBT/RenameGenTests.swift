import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.12 draws (design §3, D14): each layout's body text, an empty
/// one's too, and whether it is one stripped line and keeps the hash; the two versions of a
/// file, with and without a twin or a decoy; which pairs a twin leaves;
/// and, from a fixed seed, how often the renamed function's body reaches
/// each class. The counts hold under this engine's generator code and this standard
/// library; a change to either, or to a list or range in `RenameGen` or
/// `RenameCase`, redraws them.
@Suite("Rename generator")
struct RenameGenTests {
    /// The cases the meta-test draws: D14's thousand, since a case is
    /// built from text alone.
    static let draws = 1_000

    @Test("""
        each layout lays the body out as named, the flat one taking out a statement's own line breaks, and one \
        stripped line is read from the text
        """)
    func layouts() {
        let inline = RenameCase(
            picks: [0, 1], layout: .inline, place: .file, bystanders: 0, twin: .absent, twinKind: .function
        )
        let three = RenameCase(
            picks: [0, 1], layout: .threeLines, place: .file, bystanders: 0, twin: .absent, twinKind: .function
        )
        let lines = RenameCase(
            picks: [0, 1], layout: .perLine, place: .file, bystanders: 0, twin: .absent, twinKind: .function
        )
        let spanning = RenameCase(
            picks: [2], layout: .threeLines, place: .file, bystanders: 0, twin: .absent, twinKind: .function
        )
        let flattened = RenameCase(
            picks: [2, 4],
            layout: .flat,
            newLayout: .inline,
            place: .file,
            bystanders: 0,
            twin: .absent,
            twinKind: .function
        )

        #expect(inline.body == "{ print(1); _ = [2, 3].count }")
        #expect(three.body == "{\n    print(1); _ = [2, 3].count\n}")
        #expect(lines.body == "{\n    print(1)\n    _ = [2, 3].count\n}")
        #expect([inline, three, lines, spanning].map(\.isMultiLine) == [false, false, true, true])
        #expect(flattened.body == "{ _ = 4 + 5; print( 7) }")
        #expect(flattened.newSource.contains("{ _ = 4 +\n        5; print(\n        7) }"))
        #expect(flattened.isMultiLine(laidOut: .flat) == false && flattened.isMultiLine(laidOut: .inline))
        #expect(flattened.sameHash && flattened.pairsRenamed == false)
        let rejoined = RenameCase(
            picks: [0, 1],
            layout: .flat,
            newLayout: .perLine,
            place: .file,
            bystanders: 0,
            twin: .absent,
            twinKind: .function
        )
        #expect(rejoined.sameHash == false)
        let empty = [RenameCase.Layout.inline, .threeLines, .perLine, .flat].map { layout in
            RenameCase(picks: [], layout: layout, place: .file, bystanders: 0, twin: .absent, twinKind: .function)
        }
        #expect(empty.map(\.body) == ["{  }", "{\n    \n}", "{\n\n}", "{  }"])
        #expect(empty.allSatisfy { $0.isMultiLine == false && $0.pairsRenamed == false })
    }

    @Test("the two versions differ in the function's name alone, after its bystanders")
    func versions() {
        let rename = RenameCase(
            picks: [3], layout: .inline, place: .staticMember, bystanders: 2, twin: .absent, twinKind: .function
        )

        #expect(rename.oldSource == """
            func keep0() { _ = 100 }
            func keep1() { _ = 101 }
            enum Holder {
            static func original() { print("six") }
            }

            """)
        #expect(rename.newSource == rename.oldSource.replacingOccurrences(of: "original", with: "renamed"))
    }

    @Test("a twin is declared after the function on the sides it is on, under the names it has there")
    func twinVersions() {
        let removed = RenameCase(
            picks: [0], layout: .inline, place: .file, bystanders: 0, twin: .removed, twinKind: .function
        )
        let swapped = RenameCase(
            picks: [0], layout: .inline, place: .file, bystanders: 0, twin: .swapped, twinKind: .initializer
        )
        let kept = RenameCase(
            picks: [1, 3], layout: .perLine, place: .file, bystanders: 0, twin: .kept, twinKind: .function
        )

        #expect(removed.oldSource == "func original() { print(1) }\nfunc copy() { print(1) }\n")
        #expect(removed.newSource == "func renamed() { print(1) }\n")
        #expect(swapped.oldSource.hasSuffix("struct Copy {\ninit() { print(1) }\n}\n"))
        #expect(swapped.newSource.hasSuffix("struct Duplicate {\ninit() { print(1) }\n}\n"))
        #expect(kept.newSource.hasSuffix("func copy() \(kept.body)\n"))
        #expect([removed, swapped, kept].map(\.pairsRenamed) == [false, false, true])
        #expect([removed, swapped, kept].map(\.pairsTwins) == [false, false, false])
        #expect(RenameCase(
            picks: [1, 3], layout: .perLine, place: .file, bystanders: 0, twin: .swapped, twinKind: .initializer
        ).pairsTwins)
    }

    @Test("a decoy is declared last on each side, under that side's name, with a body of two stripped lines")
    func decoyVersions() {
        let rename = RenameCase(
            picks: [0],
            layout: .inline,
            newLayout: .inline,
            place: .file,
            bystanders: 0,
            twin: .removed,
            twinKind: .function,
            decoy: true
        )

        #expect(rename.oldSource == """
            func original() { print(1) }
            func copy() { print(1) }
            func former() {
                _ = 200
                _ = 201
            }

            """)
        #expect(rename.newSource == "func renamed() { print(1) }\nfunc latter() \(RenameCase.decoyBody)\n")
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
            "a body of no stripped line": 257,
            "a body of one stripped line": 539,
            "a body of several stripped lines": 204,
            "a decoy pair": 464,
            "a decoy pair beside an unpaired rename": 403,
            "a pair a function twin blocks": 71,
            "a pair beside an initialiser twin": 51,
            "layout: flat": 335,
            "layout: inline": 248,
            "layout: perLine": 205,
            "layout: threeLines": 212,
            "one stripped line before, several after": 45,
            "one stripped line over three lines": 92,
            "place: file": 223,
            "place: member": 228,
            "place: privateFile": 281,
            "place: staticMember": 268,
            "several stripped lines before, one after": 54,
            "twin: function added": 122,
            "twin: function kept": 133,
            "twin: function removed": 140,
            "twin: function swapped": 139,
            "twin: initializer added": 71,
            "twin: initializer kept": 66,
            "twin: initializer removed": 63,
            "twin: initializer swapped": 78,
            "twin: absent": 188
        ])
    }
}
