//
//  AnchorLayout.swift
//  SwiftStatsCoreTests
//
//  How P6.5 lays a snippet's lines out as a file's bytes (design §4.3,
//  D14's walk): with or without a byte order mark, every line break an LF,
//  every one a CR LF, or a mix of a lone CR, a CR LF and an LF in turn,
//  and with or without a break after the last line. Twelve layouts, every
//  snippet walked through all of them. The mix starts with the lone CR and
//  puts a CR LF after it, so a lone CR is never followed by an LF (which
//  would make one CR LF of two breaks), even before an empty line.
//

import Testing

/// How a snippet's lines become a file's bytes.
struct AnchorLayout: Sendable, Hashable, CustomTestStringConvertible {
    /// The breaks between a layout's lines.
    enum Ending: Sendable, Hashable, CaseIterable {
        /// Every break a CR LF.
        case carriageReturnLineFeed
        /// Every break an LF.
        case lineFeed
        /// A lone CR, a CR LF and an LF in turn, from the first break.
        case mixed
    }

    /// The mixed layout's breaks, in turn.
    static let mixedBreaks = [Array("\r".utf8), Array("\r\n".utf8), Array("\n".utf8)]
    /// Every layout: mark, then ending, then trailing break, in that order.
    static let all = [false, true].flatMap { byteOrderMark in
        Ending.allCases.flatMap { ending in
            [false, true].map { trailingBreak in
                Self(byteOrderMark: byteOrderMark, ending: ending, trailingBreak: trailingBreak)
            }
        }
    }

    /// Whether the file starts with a byte order mark.
    let byteOrderMark: Bool
    /// The breaks between its lines.
    let ending: Ending
    /// Whether a break follows its last line.
    let trailingBreak: Bool

    /// The mark, ending and trailing break, as words.
    var testDescription: String {
        let mark = byteOrderMark ? "BOM" : "no BOM"
        let breaks: String
        switch ending {
        case .carriageReturnLineFeed:
            breaks = "CR LF"
        case .lineFeed:
            breaks = "LF"
        case .mixed:
            breaks = "mixed"
        }
        return "\(mark), \(breaks), " + (trailingBreak ? "a break at the end" : "no break at the end")
    }

    /// This layout with an LF for every break, its mark and trailing break kept.
    var withLineFeeds: Self {
        Self(byteOrderMark: byteOrderMark, ending: .lineFeed, trailingBreak: trailingBreak)
    }

    /// This layout with no byte order mark, its breaks kept.
    var withoutMark: Self {
        Self(byteOrderMark: false, ending: ending, trailingBreak: trailingBreak)
    }

    /// The bytes of the break after line `index` (from 0).
    func lineBreak(after index: Int) -> [UInt8] {
        switch ending {
        case .carriageReturnLineFeed:
            Array("\r\n".utf8)
        case .lineFeed:
            Array("\n".utf8)
        case .mixed:
            Self.mixedBreaks[index % Self.mixedBreaks.count]
        }
    }
}
