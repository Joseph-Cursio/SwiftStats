//
//  BuilderJoinModelTests+Base.swift
//  SwiftStatsCoreTests
//
//  A base for `BuilderJoinModel`'s self-tests with the shape of the
//  generator's and easy numbers, set down by hand and parsed from nothing.
//  A row is 100 bytes, and row `n` starts at byte `(n - 1) * 100`. A line
//  of One.swift is a row. A line of Two.swift is half a row, so Two.swift's
//  line at the start of row `n` is `2n - 1`, and one offset has another
//  line in each file. A slot stands 10 bytes into its row.
//
//  | Row | One.swift | Two.swift |
//  |---|---|---|
//  | 2 | a free function | |
//  | 3 | `struct Aa` to row 6 | `extension Aa` to row 12 |
//  | 5 | an `#if` | |
//  | 6 | an `#if` | an `#if` |
//  | 7 | `struct Bb` to row 10 | |
//  | 8 | `struct Inner` to row 9 | |
//  | 11 | `class Cc` to row 12 | |
//  | 12 | | an `#if` |
//  | 13 | `extension String` to row 14 | `enum Dd` |
//  | 14 | | `extension String` |
//  | 15 | `struct Book` to row 16 | `struct Book` to row 16 |
//
//  Written from the same words as the model; its author had not read the
//  files under `Sources/SwiftStatsCore/Coupling` or their tests.
//

@testable import SwiftStatsCore

extension BuilderJoinModelTests {
    /// The records, by their places in the base's list.
    enum SampleRecord: Int, CaseIterable {
        case aaStruct
        case bbStruct
        case innerStruct
        case ccClass
        case stringOne
        case bookOne
        case aaExtension
        case ddEnum
        case stringTwo
        case bookTwo
    }

    /// The slots, by their places in the base's list.
    enum SamplePlace: Int, CaseIterable {
        /// In One.swift's free function.
        case free
        /// In `Aa`'s struct; no file has an `#if` there.
        case aaPlain
        /// In `Aa`'s struct; One.swift alone has an `#if` there.
        case aaOneIf
        /// In `Aa`'s struct; both files have an `#if` there.
        case aaBothIf
        /// In `Inner`.
        case inner
        /// In `Bb`, after `Inner`.
        case outer
        /// In `Cc`, where Two.swift has `Aa`'s extension and an `#if`.
        case ccBody
        /// In One.swift's `Book`, where Two.swift has the other.
        case bookOne
        /// In `Aa`'s extension.
        case aaExtension
        /// In Two.swift's `Book`.
        case bookTwo
    }

    /// The self-tests' base.
    enum Sample {
        /// The first file.
        static let one = "Sources/Lib/One.swift"
        /// The second.
        static let two = "Sources/Lib/Two.swift"
        /// The bytes of a row, and of a line of One.swift.
        private static let rowWidth = 100
        /// The bytes of a line of Two.swift.
        private static let halfRow = 50
        /// Where a slot stands in its row.
        private static let inset = 10
        /// The rows of each file.
        private static let rowCount = 16

        /// The rows, by number.
        private static let row2 = 2, row3 = 3, row4 = 4, row5 = 5, row6 = 6, row7 = 7, row8 = 8, row9 = 9
        /// The later rows.
        private static let row10 = 10, row11 = 11, row12 = 12, row13 = 13, row14 = 14, row15 = 15, row16 = 16

        /// The base.
        static let base = BuilderJoinModel.Base(
            module: "Lib",
            files: [
                BuilderJoinModel.SourceFile(
                    name: one,
                    lineStarts: Array(stride(from: 0, to: rowCount * rowWidth, by: rowWidth)),
                    conditionals: [rows(row5, row6)]
                ),
                BuilderJoinModel.SourceFile(
                    name: two,
                    lineStarts: Array(stride(from: 0, to: rowCount * rowWidth, by: halfRow)),
                    conditionals: [rows(row6, row6), rows(row12, row12)]
                )
            ],
            records: [
                record("Aa", one, row3, row6, isExtension: false),
                record("Bb", one, row7, row10, isExtension: false),
                record("Bb.Inner", one, row8, row9, isExtension: false),
                record("Cc", one, row11, row12, isExtension: false),
                record("String", one, row13, row14, isExtension: true),
                record("Book", one, row15, row16, isExtension: false),
                record("Aa", two, row3, row12, isExtension: true),
                record("Dd", two, row13, row13, isExtension: false),
                record("String", two, row14, row14, isExtension: true),
                record("Book", two, row15, row16, isExtension: false)
            ],
            slots: [
                slot(.free, one, row2, [], isConditional: false),
                slot(.aaPlain, one, row4, [.aaStruct], isConditional: false),
                slot(.aaOneIf, one, row5, [.aaStruct], isConditional: true),
                slot(.aaBothIf, one, row6, [.aaStruct], isConditional: true),
                slot(.inner, one, row9, [.innerStruct, .bbStruct], isConditional: false),
                slot(.outer, one, row10, [.bbStruct], isConditional: false),
                slot(.ccBody, one, row12, [.ccClass], isConditional: false),
                slot(.bookOne, one, row16, [.bookOne], isConditional: false),
                slot(.aaExtension, two, row4, [.aaExtension], isConditional: false),
                slot(.bookTwo, two, row16, [.bookTwo], isConditional: false)
            ],
            splitPath: "Book"
        )

        /// The bytes from the start of row `first` to the end of `last`.
        private static func rows(_ first: Int, _ last: Int) -> Range<Int> {
            (first - 1) * rowWidth..<last * rowWidth
        }

        /// The line of `file` at `offset`.
        private static func line(_ offset: Int, in file: String) -> Int {
            offset / (file == one ? rowWidth : halfRow) + 1
        }

        /// The record of `type` from row `first` to `last` of `file`.
        private static func record(
            _ type: String,
            _ file: String,
            _ first: Int,
            _ last: Int,
            isExtension: Bool
        ) -> BuilderJoinModel.Record {
            let range = rows(first, last)
            return BuilderJoinModel.Record(
                type: type,
                isExtension: isExtension,
                file: file,
                range: range,
                line: line(range.lowerBound, in: file)
            )
        }

        /// The slot in `row` of `file`.
        private static func slot(
            _ place: SamplePlace,
            _ file: String,
            _ row: Int,
            _ enclosing: [SampleRecord],
            isConditional: Bool
        ) -> BuilderJoinModel.Slot {
            let offset = rows(row, row).lowerBound + inset
            return BuilderJoinModel.Slot(
                name: "\(place)",
                file: file,
                offset: offset,
                line: line(offset, in: file),
                isConditional: isConditional,
                enclosing: enclosing.map(\.rawValue)
            )
        }
    }
}
