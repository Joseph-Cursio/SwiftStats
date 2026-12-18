//
//  OrderKeySetsTests.swift
//  SwiftStatsCoreTests
//
//  What `OrderKeySets` holds (M7b PBT round 2, design §4.2, R2.17). The
//  walk over the comparators shows nothing about a tie its keys don't
//  have, so each array's are pinned here: its keys are distinct by their
//  scalars, it has every tie it is meant to have, and each part of a key
//  decides some pair against the part after it. Nothing here calls a
//  comparator.
//

@testable import SwiftStatsCore
import Testing

/// The comparators' keys are distinct and tie in every way they should.
@Suite("Order key sets")
struct OrderKeySetsTests {
    private typealias Part = OrderKeySets.Part

    /// A way two keys tie, or nearly: both have the same parts up to one
    /// place, and there the case holds.
    enum Tie: CaseIterable, Sendable {
        /// Two texts with a scalar past U+FFFF where one has U+E000 to
        /// U+FFFF, which UTF-16 orders the other way.
        case astral
        /// Two texts that differ only in the case of ASCII letters.
        case asciiCase
        /// One key begins the other.
        case keyPrefix
        /// One text is the other and a combining mark.
        case mark
        /// Two texts whose NFC orders them one way and whose scalars the
        /// other.
        case normalForm
        /// A number and a text.
        case numberAndText
        /// 2 and 10, which their digits order the other way.
        case numbers
        /// Two spellings of one text, the rest of the keys equal.
        case spelling
        /// Two spellings of one text, and a next part that orders the
        /// other way from their scalars.
        case spellingThenPart
        /// One text begins the other.
        case textPrefix
    }

    /// One array: its name, its keys' parts, and what it should hold.
    struct KeySet: Sendable, CustomTestStringConvertible {
        /// The array's name.
        let testDescription: String
        /// Each key's parts.
        let keys: [[OrderKeySets.Part]]
        /// How many keys a `Set` of them would keep.
        let keptBySet: Int
        /// How many parts decide some pair.
        let deciding: Int
        /// The ties that can't come in its keys.
        let without: Set<Tie>
    }

    /// The arrays. A text alone has no second part; only a list and an
    /// item's key have no fixed length, and only an item's key has a number
    /// where another has a text; and a count's parts are all places in lists.
    static let sets = [
        KeySet(
            testDescription: "texts",
            keys: OrderKeySets.texts.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.texts).count,
            deciding: 1,
            without: [.keyPrefix, .numberAndText, .numbers, .spellingThenPart]
        ),
        KeySet(
            testDescription: "lists",
            keys: OrderKeySets.lists.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.lists).count,
            deciding: 3,
            without: [.numberAndText, .numbers]
        ),
        KeySet(
            testDescription: "itemKeys",
            keys: OrderKeySets.itemKeys.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.itemKeys).count,
            deciding: 3,
            without: []
        ),
        KeySet(
            testDescription: "places",
            keys: OrderKeySets.places.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.places).count,
            deciding: 2,
            without: [.keyPrefix, .numberAndText]
        ),
        KeySet(
            testDescription: "problems",
            keys: OrderKeySets.problems.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.problems).count,
            deciding: 3,
            without: [.keyPrefix, .numberAndText]
        ),
        KeySet(
            testDescription: "counts",
            keys: OrderKeySets.counts.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.counts).count,
            deciding: 3,
            without: Set(Tie.allCases)
        ),
        KeySet(
            testDescription: "identities",
            keys: OrderKeySets.identities.map(OrderKeySets.parts),
            keptBySet: Set(OrderKeySets.identities).count,
            deciding: 5,
            without: [.keyPrefix, .numberAndText, .numbers]
        )
    ]

    /// How many keys an array may have: about thirty, so that a walk over
    /// every triple takes about 27,000 steps.
    private static let sizes = 29...36

    /// The text of `part`'s scalars; nil for a number.
    private static func text(_ part: Part) -> String? {
        switch part {
        case .number:
            nil

        case .scalars(let scalars), .text(let scalars):
            String(String.UnicodeScalarView(scalars))
        }
    }

    /// Whether `lhs` comes before `rhs`: numbers by value, texts by their
    /// scalars; false for two unlike parts.
    private static func precedes(_ lhs: Part, _ rhs: Part) -> Bool {
        switch (lhs, rhs) {
        case let (.number(first), .number(second)):
            first < second

        case let (.text(first), .text(second)), let (.scalars(first), .scalars(second)):
            first.lexicographicallyPrecedes(second)

        default:
            false
        }
    }

    /// The ties of the texts `first` and `second`, which are distinct.
    private static func ties(_ first: String, _ second: String) -> Set<Tie> {
        var found: Set<Tie> = []
        let (left, right) = (Array(first.unicodeScalars), Array(second.unicodeScalars))
        if first.lowercased().unicodeScalars.elementsEqual(second.lowercased().unicodeScalars),
           left.allSatisfy(\.isASCII) {
            found.insert(.asciiCase)
        }
        if right.starts(with: left) {
            found.insert(.textPrefix)
            if right.count == left.count + 1, right[left.count].properties.canonicalCombiningClass != .notReordered {
                found.insert(.mark)
            }
        }
        if left.lexicographicallyPrecedes(right) {
            if second < first {
                found.insert(.normalForm)
            }
            if second.utf16.lexicographicallyPrecedes(first.utf16) {
                found.insert(.astral)
            }
        }
        return found
    }

    /// The ties of the distinct keys `first` and `second`, at the first
    /// place where they differ, read from `first`'s side.
    private static func ties(_ first: [Part], _ second: [Part]) -> Set<Tie> {
        guard let place = zip(first, second).enumerated().first(where: { $1.0 != $1.1 })?.offset else {
            return first.count < second.count ? [.keyPrefix] : []
        }
        switch (text(first[place]), text(second[place])) {
        case let (.some(left), .some(right)) where left == right:
            guard first[place] != second[place], precedes(first[place], second[place]) else {
                return []
            }
            if first[(place + 1)...] == second[(place + 1)...] {
                return [.spelling]
            }
            let next = place + 1
            let opposed = next < min(first.count, second.count) && precedes(second[next], first[next])
            return opposed ? [.spellingThenPart] : []

        case let (.some(left), .some(right)):
            return ties(left, right)

        case (nil, nil):
            return first[place] == .number(2) && second[place] == .number(10) ? [.numbers] : []

        case (nil, .some):
            return [.numberAndText]

        case (.some, nil):
            return []
        }
    }

    /// Whether the part at `place` decides some pair of `keys` against the
    /// part after it, or, where no key has a later part, decides one at all.
    private static func decides(_ place: Int, in keys: [[Part]], last: Bool) -> Bool {
        keys.contains { first in
            keys.contains { second in
                guard first.count > place, second.count > place, first[..<place] == second[..<place],
                      precedes(first[place], second[place]) else {
                    return false
                }
                let next = place + 1
                return last || next < min(first.count, second.count) && precedes(second[next], first[next])
            }
        }
    }

    @Test("an array has about thirty keys, every two distinct by their scalars", arguments: sets)
    func distinctKeys(_ set: KeySet) {
        #expect(Self.sizes.contains(set.keys.count), "\(set.keys.count) keys")
        #expect(Set(set.keys).count == set.keys.count)
    }

    @Test("a `Set` of the keys would drop some of every array that has texts, and none of the counts", arguments: sets)
    func setsDropKeys(_ set: KeySet) {
        let hasTexts = set.without.contains(.spelling) == false
        #expect((set.keptBySet < set.keys.count) == hasTexts, "a Set keeps \(set.keptBySet) of \(set.keys.count)")
    }

    @Test("an array has every tie its keys can have", arguments: sets)
    func everyTie(_ set: KeySet) {
        var found: Set<Tie> = []
        for first in set.keys {
            for second in set.keys where first != second {
                found.formUnion(Self.ties(first, second))
            }
        }
        #expect(found == Set(Tie.allCases).subtracting(set.without))
    }

    @Test("each part of a key decides some pair, with the part after it ordering the other way", arguments: sets)
    func everyPartDecides(_ set: KeySet) {
        for place in 0..<set.deciding {
            #expect(Self.decides(place, in: set.keys, last: place == set.deciding - 1), "part \(place)")
        }
        #expect(set.keys.map(\.count).max() == set.deciding)
    }
}
