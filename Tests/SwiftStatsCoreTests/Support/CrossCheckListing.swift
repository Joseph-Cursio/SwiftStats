//
//  CrossCheckListing.swift
//  SwiftStatsCoreTests
//
//  A cross-check item as the tests compare it (M7b, design §6.6, §6.7):
//  family, side, kind and key, the key spelled as the PBT reference
//  (`CrossCheckReference.Item`) spells it, so the product's items and the
//  reference's compare as values. An endpoint's parts are its module, type
//  path, file and kind class; a referrer's key is the referenced type's
//  parts then the owner's or the container's description; a cycle's is
//  its members' parts in code point order, joined. Two listings are equal
//  when their keys have the same scalars: `String`'s `==` would take a key
//  in another spelling for the one design erratum E14 asks for.
//

@testable import SwiftStatsCore

/// A cross-check item by family, side, kind and key.
struct CrossCheckListing: Hashable, Sendable, CustomStringConvertible {
    /// The family's raw value.
    let family: String
    /// The side's raw value; nil for a module value.
    let side: String?
    /// The kind's raw value.
    let kind: String
    /// The key, as the reference spells it.
    let key: [String]

    /// The listing on one line, for a failure's message.
    var description: String {
        "\(family)/\(side ?? "-") \(kind): " + key.joined(separator: " | ")
    }

    /// The listing of the product's `item`.
    init(_ item: CrossCheckItem) {
        family = item.family.rawValue
        side = item.side?.rawValue
        kind = item.kind.rawValue
        key = Self.key(of: item.detail)
    }

    /// The listing of the reference's `item`.
    init(_ item: CrossCheckReference.Item) {
        family = item.family.rawValue
        side = item.side?.rawValue
        kind = item.kind.rawValue
        key = item.key
    }

    /// A listing spelled out, for an expectation.
    init(family: String, side: String?, kind: String, key: [String]) {
        self.family = family
        self.side = side
        self.kind = kind
        self.key = key
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.family == rhs.family && lhs.side == rhs.side && lhs.kind == rhs.kind
            && areSpelledAlike(lhs.key, rhs.key)
    }

    /// Whether `lhs` and `rhs` are the same texts, scalar for scalar.
    static func areSpelledAlike(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs == rhs && zip(lhs, rhs).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    /// The parts of `endpoint`: module, type path, file and kind class.
    static func parts(_ endpoint: CrossCheckEndpoint) -> [String] {
        [endpoint.module, endpoint.typePath, endpoint.typeFile, endpoint.kindClass.rawValue]
    }

    /// The listings of `report`'s items, in its order.
    static func listings(_ report: CrossCheckReport) -> [Self] {
        report.items.map(Self.init)
    }

    /// The key of an item with `detail`.
    private static func key(of detail: CrossCheckItem.Detail) -> [String] {
        switch detail {
        case .indexPair(let pair):
            return [pair.fromModule, pair.toModule]
        case .syntaxPair(let pair):
            return [pair.fromModule, pair.toModule]
        case .moduleValue(let value):
            return [value.module, value.value]
        case .indexEdge(let edge):
            return parts(edge.source) + parts(edge.target)
        case .syntaxEdge(let edge):
            return parts(edge.source) + parts(edge.target)
        case .indexReferrer(let referrer):
            return parts(referrer.target) + (referrer.source.map(parts) ?? [referrer.fromContainer ?? ""])
        case .syntaxReferrer(let referrer):
            return parts(referrer.target) + parts(referrer.source)
        case .cycle(let cycle, _):
            let ordered = cycle.members.map(parts).sorted { first, second in
                first.lexicographicallyPrecedes(second) { lhs, rhs in
                    lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
                }
            }
            return Array(ordered.joined())
        case .testModule(let module):
            return [module.module]
        }
    }
}
