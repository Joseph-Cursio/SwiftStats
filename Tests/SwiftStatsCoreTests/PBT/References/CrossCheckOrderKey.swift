//
//  CrossCheckOrderKey.swift
//  SwiftStatsCoreTests
//
//  Where a cross-check item sorts, restated from M7b design §6.7's words
//  and the lists it points to, never from the product's comparator (M7b PBT
//  round 2, design §4.1). §6.7: "family order, then kind in list
//  order, then side (`index`, `syntax`, `null`), then the item's key, then
//  its position", the key "a list of texts compared element by element with
//  `NFC.precedes`, `CodePointOrder` breaking ties". The family order is
//  §6.6's, the kind order §6.3's table, and a module value's place §6.6's
//  value order, each written out below. A cycle's key is its first member's
//  parts, its size, then every member's parts in key order, and an
//  endpoint's parts are (module, typePath, typeFile, kindClass, localTo).
//
//  Where the words leave a choice, the model reads them so:
//  - a tie is broken at the element where it arises, before the next
//    element is read;
//  - a cycle's size is a number, so 2 comes before 10;
//  - a list that begins another comes first;
//  - the position is (file, line, column), its file compared as the key's
//    texts are. A missing one comes last: §6.7 puts the null side last, and
//    §6.6 gives a null position only "when no reference has a position", so
//    a placed reference comes before an unplaced one;
//  - a missing `localTo` is the empty text, as in §3.6's identity;
//  - the cycles an item overlaps are ordered by the cycle key.
//
//  The model shares with the product the item's types and two helpers,
//  `NFC.precedes` and `CodePointOrder.precedes`, which tests of their own
//  pin. It sorts a cycle's members itself, so an item whose members are
//  listed out of order keeps its place, and their listing is checked apart.
//

@testable import SwiftStatsCore

/// A place in the cross-check's order: an item's, an endpoint's, a cycle's
/// or a `countsBySide` entry's. Two keys tie exactly when they are equal.
struct CrossCheckOrderKey: Comparable, Sendable {
    /// One element of a key.
    enum Part: Equatable, Sendable {
        /// A null.
        case absent
        /// A place in a fixed list, a cycle's size, a line or a column.
        case number(Int)
        /// A text.
        case text(String)

        /// Equal numbers, nulls, or texts of the same scalars: `String`'s
        /// `==` would take two spellings of one text as equal, which the
        /// order tells apart.
        static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case let (.number(first), .number(second)):
                first == second

            case let (.text(first), .text(second)):
                first.unicodeScalars.elementsEqual(second.unicodeScalars)

            case (.absent, .absent):
                true

            default:
                false
            }
        }

        /// Whether `lhs` comes before `rhs`: numbers by value, texts by
        /// their NFC, then by their scalars, and a null last. No two keys
        /// hold a number and a text at one place (a cycle's size always
        /// follows five parts); a number would come first.
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case let (.number(first), .number(second)):
                return first < second

            case let (.text(first), .text(second)):
                if NFC.precedes(first, second) {
                    return true
                }
                return NFC.precedes(second, first) == false && CodePointOrder.precedes(first, second)

            case (.number, .text), (.number, .absent), (.text, .absent):
                return true

            default:
                return false
            }
        }
    }

    /// §6.6's families, in its one order.
    static let familyOrder = ["modulePairs", "moduleValues", "edges", "referrers", "cycles", "testModules"]

    /// §6.3's table, rows 1 to 28, then `unclassified`.
    static let kindOrder = [
        "buildConfiguration", "pluginTarget", "noIndexValue", "noSyntaxValue", "identityShared",
        "crossModuleCycle", "crossModule", "systemModule", "reexport", "testScope",
        "extensionPlacement", "nestingFamily", "localTypePlacement", "qualifierReference", "signatureExpression",
        "attributeName", "ownerlessReferrer", "nestedFunctionCall", "localTypeConstructor", "labels",
        "inferredReceiver", "implicitMemberCase", "overloadMerge", "receiverSplit", "typealiasExpansion",
        "callableValue", "implicitOnly", "unindexedSymbol",
        "unclassified"
    ]

    /// §6.7's sides; a null side comes after both.
    static let sideOrder = ["index", "syntax"]

    /// §6.6's module values, "in that order".
    static let valueOrder = ["ceAll", "cePackage", "caDirect", "caTests", "instability"]

    /// The lists compared, one after the other: for an item its family,
    /// kind and side, then its key, then its position. They stay apart so
    /// that a short key's position never meets a longer key's text.
    let sections: [[Part]]

    /// `item`'s place among a block's items.
    init(_ item: CrossCheckItem) {
        let place = [
            Self.place(of: item.family.rawValue, in: Self.familyOrder),
            Self.place(of: item.kind.rawValue, in: Self.kindOrder),
            Self.place(of: item.side?.rawValue, in: Self.sideOrder)
        ]
        sections = [place, Self.key(of: item.detail), Self.position(of: item.detail)]
    }

    /// `count`'s place in `countsBySide`, which is "in kind, family, side
    /// order".
    init(count: CrossCheckCount) {
        sections = [
            [
                Self.place(of: count.kind.rawValue, in: Self.kindOrder),
                Self.place(of: count.family?.rawValue, in: Self.familyOrder),
                Self.place(of: count.side?.rawValue, in: Self.sideOrder)
            ]
        ]
    }

    /// `endpoint`'s place among a cycle's members.
    init(endpoint: CrossCheckEndpoint) {
        sections = [Self.parts(endpoint)]
    }

    /// The place of a cycle of `members`, in whatever order they are
    /// listed, among the cycles an item overlaps.
    init(cycle members: [CrossCheckEndpoint]) {
        sections = [Self.cycleKey(members)]
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sections.lexicographicallyPrecedes(rhs.sections) { first, second in
            first.lexicographicallyPrecedes(second, by: Part.precedes)
        }
    }

    /// `name`'s place in `list`: a null after every name, and a name the
    /// design doesn't list after those it does.
    private static func place(of name: String?, in list: [String]) -> Part {
        guard let name else {
            return .absent
        }
        return .number(list.firstIndex(of: name) ?? list.count)
    }

    /// §6.7's endpoint parts.
    private static func parts(_ endpoint: CrossCheckEndpoint) -> [Part] {
        [
            .text(endpoint.module), .text(endpoint.typePath), .text(endpoint.typeFile),
            .text(endpoint.kindClass.rawValue), .text(endpoint.localTo ?? "")
        ]
    }

    /// The key of a cycle of `members`: "the first member's parts, then
    /// the size, then every member's parts in key order".
    private static func cycleKey(_ members: [CrossCheckEndpoint]) -> [Part] {
        let ordered = members.map(Self.init(endpoint:)).sorted().flatMap(\.sections)
        return (ordered.first ?? []) + [.number(members.count)] + ordered.joined()
    }

    /// The family's key, by §6.7's list.
    private static func key(of detail: CrossCheckItem.Detail) -> [Part] {
        switch detail {
        case .indexPair(let pair):
            [.text(pair.fromModule), .text(pair.toModule)]

        case .syntaxPair(let pair):
            [.text(pair.fromModule), .text(pair.toModule)]

        case .moduleValue(let value):
            [.text(value.module), place(of: value.value, in: valueOrder)]

        case .indexEdge(let edge):
            parts(edge.source) + parts(edge.target)

        case .syntaxEdge(let edge):
            parts(edge.source) + parts(edge.target)

        case .indexReferrer(let referrer):
            parts(referrer.target) + (referrer.source.map(parts) ?? [text(referrer.fromContainer)])

        case .syntaxReferrer(let referrer):
            parts(referrer.target) + parts(referrer.source)

        case .cycle(let cycle, _):
            cycleKey(cycle.members)

        case .testModule(let module):
            [.text(module.module)]
        }
    }

    /// The item's first reference, for the items §6.6 gives one; empty
    /// for the rest.
    private static func position(of detail: CrossCheckItem.Detail) -> [Part] {
        switch detail {
        case .indexEdge(let edge):
            [text(edge.file), number(edge.line), number(edge.column)]

        case .indexReferrer(let referrer):
            [text(referrer.file), number(referrer.line), number(referrer.column)]

        case .syntaxEdge(let edge):
            [text(edge.file), number(edge.line)]

        case .cycle, .indexPair, .moduleValue, .syntaxPair, .syntaxReferrer, .testModule:
            []
        }
    }

    /// `value` as an element.
    private static func text(_ value: String?) -> Part {
        value.map(Part.text) ?? .absent
    }

    /// `value` as an element.
    private static func number(_ value: Int?) -> Part {
        value.map(Part.number) ?? .absent
    }
}
