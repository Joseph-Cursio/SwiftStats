//
//  OrderKeySets.swift
//  SwiftStatsCoreTests
//
//  Fixed keys for the walk over the comparators that M7b's output is sorted
//  by (M7b PBT round 2, design §4.2, R2.17): about thirty for each, chosen
//  so that most pairs tie on something. They are walked, not drawn, so
//  there is no census; `OrderKeySetsTests` checks what they hold.
//
//  They are arrays, never `Set`s. `String`'s `==` takes two spellings of
//  one text as equal, and so do the types built from texts, so a `Set`
//  would drop the pairs a code point tie-break is for. Two keys are distinct
//  when their `Part`s are, which hold a text's scalars.
//
//  | Comparator | Keys |
//  |---|---|
//  | `CodePointOrder.precedes` on texts | `texts` |
//  | `FunctionCouplingMapper.textPrecedes` | `texts` |
//  | `NFC.precedes` | `texts` |
//  | `CodePointOrder.precedes` on lists | `lists` |
//  | `CrossCheckOrder.precedes` | `itemKeys` |
//  | `TypeReferenceAttribution.Place.precedes` | `places` |
//  | `FunctionCouplingMapper.Problem.precedes` | `problems` |
//  | `CrossCheckCount.precedes` | `counts` |
//  | `SyntaxTypeIdentity.precedes` | `identities` |
//
//  The keys of one array stand in no order that means anything. In a key
//  of several parts each part decides some pair against the part after it,
//  so a comparator that reads them in another order is seen.
//

@testable import SwiftStatsCore

/// Fixed keys for the comparators' walk.
enum OrderKeySets {
    /// One part of a key, as the comparators tell parts apart.
    enum Part: Hashable, Sendable {
        /// A number, or a place in a fixed list.
        case number(Int)
        /// A text in code point order inside a key whose other texts are
        /// listed in NFC (`CrossCheckOrder.scalars`), by its scalars.
        case scalars([Unicode.Scalar])
        /// A text, by its scalars.
        case text([Unicode.Scalar])

        /// The part of `text`.
        static func spelled(_ text: String) -> Self {
            .text(Array(text.unicodeScalars))
        }
    }

    /// `É`, precomposed. In NFC it comes after `F`, and decomposed its
    /// first scalar comes before.
    private static let upper = "\u{C9}"
    /// `upper`, decomposed.
    private static let upperDecomposed = "E\u{301}"
    /// `é`, precomposed.
    private static let lower = "\u{E9}"
    /// `lower`, decomposed.
    private static let lowerDecomposed = "e\u{301}"
    /// A scalar past U+FFFF: its UTF-16 begins with a surrogate, which
    /// comes before `replacement`, while its scalar comes after.
    private static let astral = "\u{10000}"
    /// U+FFFD.
    private static let replacement = "\u{FFFD}"
    /// A number after 1, and before `many` though its digit comes after.
    private static let few = 2
    /// A number after `few`.
    private static let many = 10

    /// Single texts: ASCII letters in both cases, prefixes, digits whose
    /// numbers order the other way, and texts of two and three spellings,
    /// alone and before letters that order the other way.
    static let texts = [
        "", "a", "A", "b", "B", "ab", "Ab", "aB", "AB", "10", "2",
        "e", "ez", "f", "F", lower, lowerDecomposed, lower + "b", lowerDecomposed + "a",
        upper, upperDecomposed,
        // A combining mark with nothing before it.
        "\u{301}",
        // The Ångström sign, Å and A with a ring: one text.
        "\u{212B}", "\u{C5}", "A\u{30A}",
        // ẹ́ with its marks joined, in canonical order and out of it: one text.
        "\u{1EB9}\u{301}", "e\u{323}\u{301}", "e\u{301}\u{323}",
        // A Hangul syllable and its letters: one text.
        "\u{AC00}", "\u{1100}\u{1161}",
        replacement, astral
    ]

    /// Lists of texts: the empty list and the empty text, lists that begin
    /// others, lists whose joined texts are one text, and a text's two
    /// spellings with a later text that orders the other way.
    static let lists: [[String]] = [
        [], [""], ["", ""], ["", "a"], ["a"], ["a", ""], ["a", "b"], ["a", "B"], ["A", "b"], ["A", "c"],
        ["ab"], ["ab", "c"], ["a", "bc"], ["a", "b", "c"], ["a", "b", "C"], ["abc"],
        ["a", "10"], ["a", "2"],
        [lower], [lowerDecomposed], [lower, "a"], [lowerDecomposed, "b"], [lower, "b"], [lowerDecomposed, "a"],
        ["a", lower, "b"], ["a", lowerDecomposed, "c"],
        ["a", upper], ["a", upperDecomposed], ["a", "E"], ["a", "F"],
        ["a", replacement], ["a", astral]
    ]

    /// Cross-check item keys: numbers by value, a number where another key
    /// has a text, texts listed in NFC and texts in code point order, and
    /// the shapes of a module value's, a cycle's and a placed edge's key.
    static let itemKeys: [[CrossCheckOrder]] = [
        [], [.number(few)], [.number(many)], [.number(few), .number(many)], [.number(many), .number(few)],
        [.listed("")], [.listed("2")], [.listed("10")], [.scalars("2")], [.scalars("10")],
        [.listed("a")], [.listed("A")], [.listed("ab")],
        [.listed("a"), .number(few)], [.listed("a"), .number(many)], [.listed("a"), .listed("2")],
        [.listed("a"), .scalars("2")], [.listed("a"), .scalars("2"), .number(1)], [.listed("b"), .number(1)],
        [.listed(lower)], [.listed(lowerDecomposed)],
        [.listed(lower), .number(few)], [.listed(lowerDecomposed), .number(many)],
        [.listed(upper)], [.listed(upperDecomposed)], [.listed("E")], [.listed("F")],
        [.scalars(upper)], [.scalars(upperDecomposed)], [.scalars("E")], [.scalars("F")],
        [.listed(replacement)], [.listed(astral)],
        [.scalars("F"), .number(1), .number(1)], [.scalars("F"), .number(1), .number(few)],
        [.scalars("F"), .number(few), .number(1)]
    ]

    /// The offsets of each file's places.
    private static let offsets: [(file: String, offsets: [Int])] = [
        ("A.swift", [0, 1, few, many]), ("a.swift", [0, few, many]), ("a.swift2", [0, 1]), ("", [0, many]),
        ("F.swift", [0, few, many]), (upper + ".swift", [0, few, many]), (upperDecomposed + ".swift", [0, few, many]),
        (lower, [1, many]), (lowerDecomposed, [1, many]), (replacement, [0, few]), (astral, [0, few]), ("e", [1, many])
    ]

    /// The line and message of each file's warnings.
    private static let warnings: [(file: String, rows: [(line: Int, message: String)])] = [
        ("A.swift", [(few, "b"), (few, "B"), (few, "bc"), (few, ""), (many, "a"), (many, "c"), (0, "z")]),
        ("a.swift", [(few, "a"), (few, "10"), (few, "2"), (many, "A"), (1, "b")]),
        ("a.swift2", [(1, "a")]),
        ("F.swift", [
            (few, "a"), (many, upper), (many, upperDecomposed), (many, "E"), (many, "F"), (many, replacement),
            (many, astral)
        ]),
        (upper + ".swift", [(few, "a"), (many, "b"), (many, lower), (many, lowerDecomposed)]),
        (upperDecomposed + ".swift", [(few, "b"), (many, "a"), (many, lower), (many, lowerDecomposed)]),
        ("", [(few, "a"), (1, "b")])
    ]

    /// Places: files at offsets that order against them, two of the names
    /// in two spellings.
    static let places = offsets.flatMap { file, offsets in
        offsets.map { TypeReferenceAttribution.Place(file: file, offset: $0) }
    }

    /// Warnings: files, lines and messages that each order against the
    /// next, with messages and files of two spellings on one line.
    static let problems = warnings.flatMap { file, rows in
        rows.map { FunctionCouplingMapper.Problem(file: file, line: $0.line, message: $0.message) }
    }

    /// Counts by side: kinds whose names order against §6.3's list,
    /// families whose names order against §6.6's, and the three sides.
    /// Each has a family, as every entry of `countsBySide` does; `counts`'
    /// entries, which have none, are never sorted. The comparator leaves
    /// the number out, so no two keys differ in it alone. An index side of
    /// a module value is only a key here: no scan gives one.
    static let counts: [CrossCheckCount] = {
        let sides: [CrossCheckSide?] = [nil, .syntax, .index]
        let kinds: [CrossCheckKind] = [.unclassified, .attributeName, .crossModule, .buildConfiguration]
        let families: [CrossCheckFamily] = [.edges, .moduleValues, .cycles]
        let slots = kinds.flatMap { kind in families.flatMap { family in sides.map { (kind, family, $0) } } }
        return slots.enumerated().map { place, slot in
            CrossCheckCount(kind: slot.0, family: slot.1, side: slot.2, count: slots.count - place)
        }
    }()

    /// Type identities: each of the five parts differing with those before
    /// it equal, and the part after it ordering the other way.
    static let identities = [
        type("Core", ""), type("Core", "Box"), type("Core", "Box", isGroup: true),
        type("Core", "Box", isGroup: true, localTo: "run"), type("Core", "Box", localTo: "run"),
        type("Core", "Box", localTo: "Run"), type("Core", "Box", localTo: "run2"), type("Core", "Box", file: "A.swift"),
        type("Core", "Box", file: "A.swift", isGroup: true, localTo: "run"),
        type("Core", "Box", file: "B.swift", isGroup: true), type("Core", "Box", file: "B.swift", localTo: "run"),
        type("Core", "Box.Lid"), type("Core", "Box.Lid", file: "A.swift"), type("Core", "BoxLid", localTo: "run"),
        type("Core", "box"),
        type("Core", upper, localTo: "a"), type("Core", upperDecomposed, localTo: "b"), type("Core", "F"),
        type("Core", "F", file: upper, isGroup: true), type("Core", "F", file: upperDecomposed),
        type("Core", "F", file: "F"),
        type("Core", "F", localTo: lower), type("Core", "F", localTo: lowerDecomposed), type("Core", "F", localTo: "e"),
        type("Core", replacement), type("Core", astral),
        type("core", "Box"), type("core", "Ant"), type("Cor", "eBox"),
        type(upper, "A"), type(upperDecomposed, "B")
    ]

    /// The type at `path` of `module`.
    private static func type(
        _ module: String,
        _ path: String,
        file: String = "",
        isGroup: Bool = false,
        localTo: String = ""
    ) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: module,
            typePath: path,
            typeFile: file,
            kindClass: isGroup ? .group : .nominal,
            localTo: localTo
        )
    }

    /// The part of a single text.
    static func parts(_ text: String) -> [Part] {
        [.spelled(text)]
    }

    /// The parts of a list of texts.
    static func parts(_ list: [String]) -> [Part] {
        list.map(Part.spelled)
    }

    /// The parts of an item's key.
    static func parts(_ key: [CrossCheckOrder]) -> [Part] {
        key.map { part in
            switch part {
            case .listed(let text):
                .spelled(text)

            case .number(let number):
                .number(number)

            case .scalars(let exact):
                .scalars(Array(exact.unicodeScalars))
            }
        }
    }

    /// The parts of a place.
    static func parts(_ place: TypeReferenceAttribution.Place) -> [Part] {
        [.spelled(place.file), .number(place.offset)]
    }

    /// The parts of a warning.
    static func parts(_ problem: FunctionCouplingMapper.Problem) -> [Part] {
        [.spelled(problem.file), .number(problem.line), .spelled(problem.message)]
    }

    /// The parts a count is ordered by: its kind, family and side, each by
    /// its place in the design's order (§6.3, §6.6, §6.7), a missing one
    /// last.
    static func parts(_ count: CrossCheckCount) -> [Part] {
        let ranks = [
            CrossCheckOrderKey.kindOrder.firstIndex(of: count.kind.rawValue),
            count.family.flatMap { CrossCheckOrderKey.familyOrder.firstIndex(of: $0.rawValue) },
            count.side.flatMap { CrossCheckOrderKey.sideOrder.firstIndex(of: $0.rawValue) }
        ]
        return ranks.map { .number($0 ?? Int.max) }
    }

    /// The parts of an identity.
    static func parts(_ identity: SyntaxTypeIdentity) -> [Part] {
        [identity.module, identity.typePath, identity.typeFile, identity.kindClass.rawValue, identity.localTo]
            .map(Part.spelled)
    }
}
