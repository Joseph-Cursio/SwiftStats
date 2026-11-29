import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.12 draws (design §3, D14): each layout's body text, an empty
/// one's too, and whether it is one stripped line; the two versions of a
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

    @Test("each layout lays the body out as named, and one stripped line is read from the text")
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

        #expect(inline.body == "{ print(1); _ = [2, 3].count }")
        #expect(three.body == "{\n    print(1); _ = [2, 3].count\n}")
        #expect(lines.body == "{\n    print(1)\n    _ = [2, 3].count\n}")
        #expect([inline, three, lines, spanning].map(\.isMultiLine) == [false, false, true, true])
        let empty = [RenameCase.Layout.inline, .threeLines, .perLine].map { layout in
            RenameCase(picks: [], layout: layout, place: .file, bystanders: 0, twin: .absent, twinKind: .function)
        }
        #expect(empty.map(\.body) == ["{  }", "{\n    \n}", "{\n\n}"])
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
            "a body of no stripped line": 245,
            "a body of one stripped line": 349,
            "a body of several stripped lines": 406,
            "a decoy pair": 485,
            "a decoy pair beside an unpaired rename": 368,
            "a pair a function twin blocks": 176,
            "a pair beside an initialiser twin": 79,
            "layout: inline": 318,
            "layout: perLine": 343,
            "layout: threeLines": 339,
            "one stripped line over three lines": 216,
            "place: file": 250,
            "place: member": 238,
            "place: privateFile": 262,
            "place: staticMember": 250,
            "twin: function added": 128,
            "twin: function kept": 141,
            "twin: function removed": 127,
            "twin: function swapped": 149,
            "twin: initializer added": 53,
            "twin: initializer kept": 80,
            "twin: initializer removed": 67,
            "twin: initializer swapped": 65,
            "twin: absent": 190
        ])
    }
}
