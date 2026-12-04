//
//  CompressionCase.swift
//  SwiftStatsCoreTests
//
//  The round trip's input (P12.1): a report of a drawn length and
//  content, and a wrong length to read its deflated bytes at. The wrong
//  length is a shift from the right one, a byte or more either way, to 0
//  (the length a shortcut for "length unknown" would take), to the whole
//  pages below it (where a read that stopped at the length would stop) or
//  to the ends of `Int`, so it is never the right length and never
//  overflows: the report holds at most four pages, far from either end.
//

import Foundation
import Testing

/// A report to deflate and read back, and a wrong length to read it at.
struct CompressionCase: Sendable, CustomTestStringConvertible {
    /// How the wrong length differs from the report's.
    enum Shift: Sendable, Equatable, CustomTestStringConvertible {
        /// Fewer bytes by the amount, which is at least 1.
        case fewer(Int)
        /// `Int.max` bytes.
        case highest
        /// `Int.min` bytes.
        case lowest
        /// More bytes by the amount, which is at least 1.
        case more(Int)
        /// No bytes, or 1 for an empty report, whose length is 0.
        case toZero
        /// The largest whole number of pages below the report's length: 0
        /// for a report of a page or less, and 1 for an empty report,
        /// which has no length below it.
        case wholePagesBelow

        /// The shift, as a failure report shows it.
        var testDescription: String {
            switch self {
            case .fewer(let amount):
                "\(amount) short"
            case .highest:
                "Int.max"
            case .lowest:
                "Int.min"
            case .more(let amount):
                "\(amount) over"
            case .toZero:
                "to 0"
            case .wholePagesBelow:
                "to the whole pages below"
            }
        }
    }

    /// The report's length in bytes.
    let size: Int
    /// What its bytes are.
    let content: CompressionContent
    /// How the wrong length differs from `size`.
    let shift: Shift

    /// The report's bytes.
    var data: Data {
        content.bytes(count: size)
    }

    /// The wrong length: `size` shifted, never `size` itself.
    var wrongLength: Int {
        switch shift {
        case .fewer(let amount):
            size - amount
        case .highest:
            Int.max
        case .lowest:
            Int.min
        case .more(let amount):
            size + amount
        case .toZero:
            size == 0 ? 1 : 0
        case .wholePagesBelow:
            size == 0 ? 1 : (size - 1) / CompressionGen.page * CompressionGen.page
        }
    }

    /// The case, as a failure report shows it: the length, the content and
    /// the wrong length, never the bytes.
    var testDescription: String {
        "\(size) bytes of \(content.testDescription), misread at \(wrongLength) (\(shift.testDescription))"
    }
}
