//
//  ComparatorLawTests.swift
//  SwiftStatsCoreTests
//
//  The comparators that M7b's output is sorted by, walked over every pair
//  and triple of fixed keys (`OrderKeySets`). A sort given a comparator that
//  breaks a law still returns a list, and on most inputs the right one, so
//  no property over the output shows one reliably; a walk shows it each
//  time. Eight of the nine are strict total orders. `NFC.precedes` is a
//  strict weak one: two spellings of one text come neither before the other.
//
//  The order each should give is written here from its doc comment, over the
//  keys' parts, and calls no comparator.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Each comparator obeys the laws of an order, and gives the one it states.
@Suite("Comparators", .tags(.pbt))
struct ComparatorLawTests {
    typealias Part = OrderKeySets.Part

    /// How a comparator orders the texts of its keys.
    enum TextOrder: Sendable {
        /// By their Unicode scalars, one by one.
        case codePoints
        /// By the UTF-8 bytes of their NFC, and no further.
        case normalForm
        /// By the UTF-8 bytes of their NFC, code points breaking a tie.
        case normalFormThenCodePoints

        /// The UTF-8 bytes of the NFC of `scalars`' text, by Foundation.
        private static func normalBytes(_ scalars: [Unicode.Scalar]) -> [UInt8] {
            Array(ComparatorLawTests.text(scalars).precomposedStringWithCanonicalMapping.utf8)
        }

        /// Below 0 when `first` comes first, above when `second` does, 0
        /// when neither.
        func compare(_ first: [Unicode.Scalar], _ second: [Unicode.Scalar]) -> Int {
            let scalars = ComparatorLawTests.compare(first.map(\.value), second.map(\.value))
            let bytes = ComparatorLawTests.compare(Self.normalBytes(first), Self.normalBytes(second))
            return switch self {
            case .codePoints:
                scalars

            case .normalForm:
                bytes

            case .normalFormThenCodePoints:
                bytes == 0 ? scalars : bytes
            }
        }
    }

    /// A law of an order.
    enum Law: CaseIterable, Sendable {
        /// No key comes before itself.
        case irreflexive
        /// No two keys each come before the other.
        case asymmetric
        /// A key before a second that is before a third is before the third.
        case transitive
        /// Two keys come neither before the other exactly when they are one
        /// to the order: never in a total order, and in NFC's when they are
        /// canonically equivalent.
        case ties
        /// The order is the one the comparator's doc comment states.
        case stated
    }

    /// A comparator over its fixed keys, which are told by their places.
    struct Comparator: Sendable, CustomTestStringConvertible {
        /// The comparator's name.
        let testDescription: String
        /// Each key's parts.
        let keys: [[Part]]
        /// How its texts are ordered.
        let texts: TextOrder
        /// Whether one key, by its place, comes before another.
        let precedes: @Sendable (Int, Int) -> Bool

        /// `before`, named `name`, over `keys`, whose parts `parts` gives.
        init<Key: Sendable>(
            _ name: String,
            _ keys: [Key],
            _ parts: (Key) -> [Part],
            _ texts: TextOrder,
            _ before: @escaping @Sendable (Key, Key) -> Bool
        ) {
            testDescription = name
            self.keys = keys.map(parts)
            self.texts = texts
            precedes = { before(keys[$0], keys[$1]) }
        }

        /// Where the stated order puts the key at `first` against the one at
        /// `second`: part by part, a key beginning the other first, a number
        /// before a text. Below 0 when it comes first, above when the other
        /// does, 0 when neither; nil where it isn't stated, between a text
        /// listed in NFC and one in code point order. No sort compares two
        /// such: of two items' keys of one length only the positions have
        /// the second, and of two lengths (an owner's referrer and a
        /// container's) a text before them differs.
        func stated(_ first: Int, _ second: Int) -> Int? {
            for (left, right) in zip(keys[first], keys[second]) {
                let compared: Int
                switch (left, right) {
                case let (.number(one), .number(two)):
                    compared = (one > two ? 1 : 0) - (one < two ? 1 : 0)

                case let (.text(one), .text(two)):
                    compared = texts.compare(one, two)

                case let (.scalars(one), .scalars(two)):
                    compared = TextOrder.codePoints.compare(one, two)

                case (.number, _):
                    compared = -1

                case (_, .number):
                    compared = 1

                case (.text, .scalars), (.scalars, .text):
                    return nil
                }
                if compared != 0 {
                    return compared
                }
            }
            return keys[first].count - keys[second].count
        }

        /// Whether the order may leave two distinct keys, at `first` and
        /// `second`, neither before the other: in NFC's, when their texts
        /// are canonically equivalent, which `String`'s `==` says.
        func isTied(_ first: Int, _ second: Int) -> Bool {
            guard case .normalForm = texts else {
                return keys[first] == keys[second]
            }
            return zip(keys[first], keys[second]).allSatisfy { left, right in
                guard case let (.text(one), .text(two)) = (left, right) else {
                    return left == right
                }
                return ComparatorLawTests.text(one) == ComparatorLawTests.text(two)
            }
        }

        /// The key at `place`, for a failure's message.
        func spelled(_ place: Int) -> String {
            let parts = keys[place].map { part in
                switch part {
                case .number(let number):
                    "\(number)"

                case .scalars(let exact):
                    "exactly \"\(ComparatorLawTests.text(exact))\""

                case .text(let scalars):
                    "\"\(ComparatorLawTests.text(scalars))\""
                }
            }
            return PBTTrace.ascii("[\(parts.joined(separator: ", "))]")
        }
    }

    /// The nine comparators behind the eight names: `CodePointOrder` has one
    /// for texts and one for lists of them.
    static let comparators = [
        Comparator(
            "CodePointOrder, texts",
            OrderKeySets.texts,
            OrderKeySets.parts,
            .codePoints,
            CodePointOrder.precedes
        ),
        Comparator(
            "CodePointOrder, lists",
            OrderKeySets.lists,
            OrderKeySets.parts,
            .codePoints,
            CodePointOrder.precedes
        ),
        Comparator("NFC", OrderKeySets.texts, OrderKeySets.parts, .normalForm, NFC.precedes),
        Comparator(
            "textPrecedes",
            OrderKeySets.texts,
            OrderKeySets.parts,
            .normalFormThenCodePoints,
            FunctionCouplingMapper.textPrecedes
        ),
        Comparator(
            "CrossCheckOrder",
            OrderKeySets.itemKeys,
            OrderKeySets.parts,
            .normalFormThenCodePoints,
            CrossCheckOrder.precedes
        ),
        Comparator("Place", OrderKeySets.places, OrderKeySets.parts, .codePoints) { $0.precedes($1) },
        Comparator(
            "Problem",
            OrderKeySets.problems,
            OrderKeySets.parts,
            .normalFormThenCodePoints,
            FunctionCouplingMapper.Problem.precedes
        ),
        Comparator("CrossCheckCount", OrderKeySets.counts, OrderKeySets.parts, .codePoints, CrossCheckCount.precedes),
        Comparator(
            "SyntaxTypeIdentity",
            OrderKeySets.identities,
            OrderKeySets.parts,
            .codePoints,
            SyntaxTypeIdentity.precedes
        )
    ]

    /// The text of `scalars`.
    private static func text(_ scalars: [Unicode.Scalar]) -> String {
        String(String.UnicodeScalarView(scalars))
    }

    /// Below 0 when `first` comes first element by element, or begins
    /// `second`; above when `second` does; 0 when they are equal.
    private static func compare<Element: Comparable>(_ first: [Element], _ second: [Element]) -> Int {
        for (left, right) in zip(first, second) where left != right {
            return left < right ? -1 : 1
        }
        return first.count - second.count
    }

    /// The laws `comparator` breaks over its keys, each with the first keys
    /// that show it.
    static func broken(_ comparator: Comparator) -> [(law: Law, keys: String)] {
        let places = comparator.keys.indices
        let before = places.map { first in places.map { comparator.precedes(first, $0) } }
        var found: [Law: [Int]] = [:]
        func note(_ law: Law, _ shown: Int...) {
            found[law] = found[law] ?? shown
        }
        for first in places {
            if before[first][first] {
                note(.irreflexive, first)
            }
            for second in places {
                let isBefore = before[first][second]
                if let stated = comparator.stated(first, second), isBefore != (stated < 0) {
                    note(.stated, first, second)
                }
                if first != second, isBefore, before[second][first] {
                    note(.asymmetric, first, second)
                }
                if first != second, (isBefore || before[second][first]) == comparator.isTied(first, second) {
                    note(.ties, first, second)
                }
                if isBefore, let third = places.first(where: { before[second][$0] && before[first][$0] == false }) {
                    note(.transitive, first, second, third)
                }
            }
        }
        return Law.allCases.compactMap { law in
            found[law].map { (law, $0.map(comparator.spelled).joined(separator: ", ")) }
        }
    }

    /// Whether `comparator` breaks no law, recording each it breaks.
    static func checkLaws(_ comparator: Comparator) -> Bool {
        let found = broken(comparator)
        #expect(found.isEmpty, "\(comparator.testDescription): \(found.map { "\($0.law) by \($0.keys)" })")
        return found.isEmpty
    }

    /// Invariant: each comparator is irreflexive, asymmetric and transitive,
    /// leaves two keys unordered only where its order has a tie (NFC's, two
    /// canonically equivalent texts), and puts each pair as its doc comment
    /// says.
    /// Why it holds: each compares part by part, and goes on to a part only
    /// where the ones before it are equal to both sides.
    /// Why it might not: `!=` written for `<`, a guard that tests one
    /// direction only, a text compared with `String`'s `==`, which takes two
    /// spellings as one, a tie left unbroken, or parts in another order.
    /// Oracle: the laws of an order, and reference (the stated order, over
    /// the keys' parts); shares `OrderKeySets`, whose ties
    /// `OrderKeySetsTests` pins, and Unicode's tables through Foundation's
    /// NFC and `String`'s `==`; planted defects: `lineNotEqualDetected`,
    /// `tieLeftDetected`, `sideBeforeFamilyDetected`.
    /// Tier: Strict (stop-ship).
    @Test(
        "each comparator is a strict order, total but for NFC's ties, and puts every pair as its doc comment says",
        .timeLimit(PBTBudget.timeLimit),
        arguments: comparators
    )
    func comparatorsAreStrictOrders(_ comparator: Comparator) {
        #expect(Self.checkLaws(comparator))
    }
}
