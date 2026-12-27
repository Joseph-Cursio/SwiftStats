//
//  CrossCheckFieldsModel.swift
//  SwiftStatsCoreTests
//
//  What every field of a cross-check item should read (M7b PBT round 2,
//  design §4.1), written from the M7b design's §6.2 (what is compared,
//  and how facts under one key merge) and §6.6 (the endpoints and the
//  table of fields per family and side), with §2.4, §5.2 and §5.4 for what
//  a stored edge or row holds, §6.7 for key order, and its opening words
//  on the two orders. From the reference's plain facts it lists every item
//  with all the fields of the table but `kind` and `explainedBy`, which
//  §6.3's rules give and other references check. The facts are ones that
//  compare: a block that compared nothing (§6.5) has no items.
//
//  The table's field names are the keys of `Item.fields`, so an item has a
//  field that shouldn't be there, or lacks one, as plainly as it has a
//  wrong one. An endpoint's texts and a container's description compare by
//  their scalars, since erratum E14 says how they are spelled
//  (`CrossCheckReference+Spelling`); every other text compares as `String`
//  does, in canonical equivalence, as the keys that merge facts do.
//
//  The model shares with the product the facts it is given (the adapter
//  `CrossCheckFactsGen.reference(_:)` copies them), the order
//  `NFC.precedes`, which `NFCTests` pins, and nothing else: the bits' names
//  are `CrossCheckReference.Mask`'s, and the code point order is written
//  out here. What each family lists is in `CrossCheckFieldsModelRun`, and a
//  product item in the same form in `+Product`.
//
//  Two things the design leaves open, and how they are read:
//  - **`sharedBy`,** where both the syntax types and the USRs of a key are
//    several: the larger number, since it counts the types that can't be
//    told apart, and the same type is on both sides.
//  - **The order of `overlapping`.** The table gives the members' order
//    only. The cycles are in the order §6.7 gives cycle items.
//

@testable import SwiftStatsCore

/// Every field of every cross-check item, from design §6.2 and §6.6.
enum CrossCheckFieldsModel {
    /// An endpoint as §6.6 lists its parts.
    struct Endpoint: Hashable, Sendable, CustomStringConvertible {
        /// The target name.
        let module: String
        /// The dotted type path.
        let typePath: String
        /// The file when the type is file-scoped, else "".
        let typeFile: String
        /// `nominal` or `extensionGroup`.
        let kindClass: String
        /// The function it is local to, when one syntax type alone holds
        /// the key and it is local.
        let localTo: String?
        /// How many syntax types or USRs hold the key, when several do.
        let sharedBy: Int?

        /// The parts §6.7 orders endpoints by.
        var parts: [String] {
            [module, typePath, typeFile, kindClass, localTo ?? ""]
        }

        /// The endpoint on one line, for a failure's message.
        var description: String {
            let shared = sharedBy.map { " x\($0)" } ?? ""
            return "(" + parts.joined(separator: "|") + shared + ")"
        }

        /// Whether the two have the same values, texts by their scalars. The
        /// parts write an absent `localTo` as "", so that is asked apart.
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.sharedBy == rhs.sharedBy && (lhs.localTo == nil) == (rhs.localTo == nil)
                && CrossCheckListing.areSpelledAlike(lhs.parts, rhs.parts)
        }
    }

    /// A field's value.
    enum Value: Hashable, Sendable {
        /// Several cycles, each by its members.
        case cycles([[Endpoint]])
        /// One endpoint.
        case endpoint(Endpoint)
        /// Several endpoints.
        case endpoints([Endpoint])
        /// A flag.
        case flag(Bool)
        /// No value.
        case null
        /// A number.
        case number(Double)
        /// A text.
        case text(String)
        /// A list of texts.
        case texts([String])

        /// A count, or none.
        static func count(_ count: Int?) -> Self {
            count.map { .number(Double($0)) } ?? .null
        }

        /// A text, or none.
        static func optional(_ text: String?) -> Self {
            text.map(Self.text) ?? .null
        }
    }

    /// One item: its family, its side and its fields by their names in
    /// §6.6's table.
    struct Item: Hashable, Sendable, CustomStringConvertible {
        /// The family's name.
        let family: String
        /// `index` or `syntax`; nil for a module value.
        let side: String?
        /// The fields.
        let fields: [String: Value]

        /// The description of the container a referrer is, "" for any other
        /// item.
        private var container: String {
            if case .text(let description) = fields["fromContainer"] {
                return description
            }
            return ""
        }

        /// The item on one line, its fields by name.
        var description: String {
            let listed = fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
            return "\(family)/\(side ?? "-") " + listed.joined(separator: ", ")
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.family == rhs.family && lhs.side == rhs.side && lhs.fields == rhs.fields
                && CrossCheckFieldsModel.sameScalars(lhs.container, rhs.container)
        }
    }

    /// Where a reference is: a stored place has all of its parts. A syntax
    /// edge's has no column.
    struct Place: Sendable {
        /// The file.
        let file: String
        /// The line.
        let line: Int
        /// The column; nil on the syntax side.
        let column: Int?

        /// Whether `lhs` is before `rhs`: by file in code point order, then
        /// line, then column (§5.1; the opening words: code points decide
        /// "the first" of anything).
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            if CrossCheckFieldsModel.sameScalars(lhs.file, rhs.file) == false {
                return CrossCheckFieldsModel.scalarsPrecede(lhs.file, rhs.file)
            }
            return (lhs.line, lhs.column ?? 0) < (rhs.line, rhs.column ?? 0)
        }
    }

    /// Every item `facts` give, with its fields, in no order that means
    /// anything.
    static func items(of facts: CrossCheckReference.Facts) -> [Item] {
        let run = CrossCheckFieldsModelRun(facts: facts)
        return run.pairItems() + run.valueItems() + run.edgeItems() + run.referrerItems()
            + run.cycleItems() + run.testModuleItems()
    }

    /// How many times each of `items` is listed, so that two lists compare
    /// whatever their order.
    static func tally(_ items: [Item]) -> [Item: Int] {
        items.reduce(into: [:]) { counts, item in
            counts[item, default: 0] += 1
        }
    }

    /// Whether the two texts have the same scalars.
    static func sameScalars(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.elementsEqual(rhs.unicodeScalars)
    }

    /// Whether `lhs` comes before `rhs` in code point order.
    static func scalarsPrecede(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
    }

    /// Whether `lhs` comes before `rhs` as §6.7 compares keys: text by
    /// text in NFC, code points between two texts NFC makes equal.
    static func keyPrecedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs) { left, right in
            if NFC.precedes(left, right) || NFC.precedes(right, left) {
                return NFC.precedes(left, right)
            }
            return scalarsPrecede(left, right)
        }
    }
}
