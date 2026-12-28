//
//  CreditAddGen.swift
//  SwiftStatsCoreTests
//
//  References credited to one edge, in two orders, for the property of
//  `TypeReferenceAttribution.Credit` (M7b PBT round 2). Each may
//  spell its target through an alias, may be in an `#if` and may have no
//  place. The files are three, of which two are ordered one way by code
//  points and the other by form C, and the offsets are few, so the least
//  place often comes twice and a later file often has a smaller offset.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Draws references to credit, in two orders.
enum CreditAddGen {
    /// One reference to credit.
    struct Add: Sendable {
        /// Whether it spells its target through a typealias.
        let isAlias: Bool
        /// Whether it is in an `#if`.
        let isConditional: Bool
        /// Where it is; nil when no one place is known.
        let place: TypeReferenceAttribution.Place?

        /// The reference in a few words.
        var testDescription: String {
            [
                isAlias ? "alias" : "name",
                isConditional ? "in #if" : nil,
                place.map { "\($0.file):\($0.offset)" } ?? "no place"
            ]
            .compactMap(\.self)
            .joined(separator: " ")
        }
    }

    /// The property's input: the references, and another order of them.
    struct Drawn: Sendable, CustomTestStringConvertible {
        /// The references, in the first order.
        let adds: [Add]
        /// The places of the second order in `adds`.
        let order: [Int]

        /// The references in the second order.
        var reordered: [Add] {
            order.map { adds[$0] }
        }

        /// The references, then the second order, in ASCII.
        var testDescription: String {
            let rows = adds.enumerated().map { "\($0.offset): \($0.element.testDescription)" }
            let second = "second order: " + order.map(String.init).joined(separator: " ")
            return PBTTrace.ascii((rows + [second]).joined(separator: "\n"))
        }
    }

    /// The files: code points put `Ze` and its accent first, form C puts
    /// it last.
    static let files = ["Zf.swift", "Ze\u{301}.swift", "Zg.swift"]
    /// The offsets (assumed: few, so that places come twice).
    static let offsets = 0...2
    /// How many references an edge is given.
    static let addCount = 0...7
    /// How often a reference spells an alias.
    static let aliasRate: Float = 0.5
    /// How often a reference is in an `#if`.
    static let conditionalRate: Float = 0.5
    /// How often a reference has no place.
    static let noPlaceRate: Float = 0.25

    /// No reference has a place.
    static let noPlace = "no reference with a place"
    /// A reference without a place beside one with a place.
    static let somePlaces = "a reference without a place beside one with"
    /// The least place comes last in neither order, so the place of the
    /// last reference isn't it.
    static let leastNotLast = "the least place last in neither order"
    /// The least place comes first in neither order.
    static let leastNotFirst = "the least place first in neither order"
    /// A later file has a smaller offset than the least place.
    static let smallerOffset = "a smaller offset in a later file"
    /// Form C puts another file first.
    static let formFile = "a file that form C puts first"
    /// The least place comes twice.
    static let leastTwice = "the least place twice"
    /// A reference that is an alias alone beside one that is conditional
    /// alone, so the two counts can be told apart.
    static let aliasAndConditional = "an alias outside #if beside a name in one"

    /// Every class, for the property and the census.
    static let labels = [
        noPlace, somePlaces, leastNotLast, leastNotFirst, smallerOffset, formFile, leastTwice, aliasAndConditional
    ]

    /// One reference.
    static let add = zip(
        Gen.bool(aliasRate),
        Gen.bool(conditionalRate),
        Gen.bool(noPlaceRate),
        Pick.element(of: files),
        Gen<Int>.value(in: offsets)
    )
    .map { isAlias, isConditional, hasNoPlace, file, offset in
        Add(
            isAlias: isAlias,
            isConditional: isConditional,
            place: hasNoPlace ? nil : TypeReferenceAttribution.Place(file: file, offset: offset)
        )
    }

    /// The input: the references, and a key for each that orders them.
    static let drawn = zip(
        add.array(of: addCount),
        Gen<Int>.value(in: 0...Int.max).array(of: addCount.upperBound...addCount.upperBound)
    )
    .map { adds, keys in
        // A shrink may shorten the keys (design D7).
        let key = { (index: Int) in index < keys.count ? keys[index] : 0 }
        return Drawn(adds: adds, order: adds.indices.sorted { (key($0), $0) < (key($1), $1) })
    }

    /// Whether `left` comes before `right`: by the file's scalars, then by
    /// the offset. It is written here and doesn't call `Place.precedes`,
    /// which the credits use.
    static func isBefore(_ left: TypeReferenceAttribution.Place, _ right: TypeReferenceAttribution.Place) -> Bool {
        let one = Array(left.file.unicodeScalars)
        let other = Array(right.file.unicodeScalars)
        return one == other ? left.offset < right.offset : one.lexicographicallyPrecedes(other)
    }

    /// The least place of `adds`, or nil when none has one.
    static func least(of adds: [Add]) -> TypeReferenceAttribution.Place? {
        adds.compactMap(\.place).min(by: isBefore)
    }

    /// Whether `left` and `right` are one place, by the file's scalars.
    static func isSame(_ left: TypeReferenceAttribution.Place?, _ right: TypeReferenceAttribution.Place?) -> Bool {
        left.map { Array($0.file.unicodeScalars) } == right.map { Array($0.file.unicodeScalars) }
            && left?.offset == right?.offset
    }

    /// The classes `drawn` is in.
    static func labels(of drawn: Drawn) -> [String] {
        let places = drawn.adds.compactMap(\.place)
        let other = drawn.reordered.compactMap(\.place)
        let isMixed = drawn.adds.contains { $0.isAlias && $0.isConditional == false }
            && drawn.adds.contains { $0.isAlias == false && $0.isConditional }
        guard let least = least(of: drawn.adds) else {
            return [noPlace] + (isMixed ? [aliasAndConditional] : [])
        }
        let classes = [
            (places.count < drawn.adds.count, somePlaces),
            ([places.last, other.last].contains { isSame($0, least) } == false, leastNotLast),
            ([places.first, other.first].contains { isSame($0, least) } == false, leastNotFirst),
            (places.contains { $0.offset < least.offset }, smallerOffset),
            (
                places.contains { ModuleNameListGen.isBeforeInFormC($0.file, least.file) },
                formFile
            ),
            (places.count { isSame($0, least) } > 1, leastTwice),
            (isMixed, aliasAndConditional)
        ]
        return classes.filter(\.0).map(\.1)
    }
}
