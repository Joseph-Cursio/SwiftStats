import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the finding-order generator draws (design D14): from a fixed
/// seed, a thousand lists reach each antecedent of the finding-order law
/// an exact number of times (findings the same byte for byte; findings
/// differing only in each part, a missing value against a present one,
/// later locations one list beginning the other, or two parts compared in
/// a row; findings alike but for the spelling of the file, the message,
/// the category, the symbol, the owner or a later location; findings the
/// order first tells apart by a file, message, category, symbol or owner
/// `String` compares neither less, greater nor equal; distinct
/// findings alike in first place, tool, rule and message, such a pair the
/// shuffle swaps, and three such findings), and each list's shuffle holds
/// the same findings. The counts hold under this engine's generator code
/// and this standard library (the neither-way counts on this runtime's
/// `String` comparison too); a change to either, or to a pool or range in
/// `FindingOrderGen`, redraws them.
@Suite("Finding order generator")
struct FindingOrderGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand lists reach each antecedent of the finding-order law an exact number of times")
    func orderClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let drawn = try FindingOrderGen.drawn.run(using: &random, limit: Self.attempts)
            for label in FindingOrderGen.orderLabels(of: drawn) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a pair alike but for the spelling of the category": 26,
            "a pair alike but for the spelling of the file": 7,
            "a pair alike but for the spelling of the later locations": 18,
            "a pair alike but for the spelling of the message": 36,
            "a pair alike but for the spelling of the owner": 18,
            "a pair alike but for the spelling of the symbol": 28,
            "a pair differing only in a value one of them is missing": 177,
            "a pair differing only in later locations, one list beginning the other": 84,
            "a pair differing only in the attachedTo": 82,
            "a pair differing only in the category": 99,
            "a pair differing only in the column": 68,
            "a pair differing only in the file": 48,
            "a pair differing only in the kind": 79,
            "a pair differing only in the later locations": 178,
            "a pair differing only in the line": 78,
            "a pair differing only in the message": 98,
            "a pair differing only in the owner": 37,
            "a pair differing only in the rule": 78,
            "a pair differing only in the severity": 75,
            "a pair differing only in the symbol": 112,
            "a pair differing only in the tool": 90,
            "a pair differing only in two parts compared in a row": 312,
            "a pair distinct, alike in first place, tool, rule and message": 560,
            "a pair equal": 912,
            "a pair first differing in the category, which String orders neither way": 20,
            "a pair first differing in the file, which String orders neither way": 12,
            "a pair first differing in the message, which String orders neither way": 29,
            "a pair first differing in the owner, which String orders neither way": 12,
            "a pair first differing in the symbol, which String orders neither way": 15,
            "a tied pair the shuffle swaps": 263,
            "three tied findings, all different": 195
        ])
    }

    @Test("each drawn list's shuffle holds the same findings, as many times each")
    func shufflesKeepFindings() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let drawn = try FindingOrderGen.drawn.run(using: &random, limit: Self.attempts)
            let counted = { (findings: [Finding]) in findings.reduce(into: [:]) { $0[$1, default: 0] += 1 } }

            #expect(counted(drawn.shuffled) == counted(drawn.findings))
            #expect((2...FindingOrderGen.longestList).contains(drawn.findings.count))
        }
    }
}
