//
//  OffsetTextGen+Labels.swift
//  SwiftStatsCoreTests
//
//  What classes a drawn pair of files is in, read from their bytes and
//  from the question's kind.
//

@testable import SwiftStatsCore

/// The classes of the two files and their question.
extension OffsetTextGen {
    /// A file with a CR that no LF follows.
    static let loneReturn = "a CR alone"
    /// A file with a CR LF.
    static let returnAndFeed = "a CR LF"
    /// A file with a byte order mark.
    static let mark = "a byte order mark"
    /// A marked file with more than one line: where a mark counted on every
    /// line, or on none, shows.
    static let markedLines = "a byte order mark before two lines"
    /// Two files of which one has a mark.
    static let oneMark = "two files, one of them marked"
    /// A line that ends in a scalar of several bytes.
    static let wideEnd = "a scalar of several bytes at a line's end"
    /// A file whose text ends in a break, so its last line is empty.
    static let emptyLastLine = "an empty last line after a break"
    /// Two files whose lines start at other offsets.
    static let otherLines = "two files with other line starts"

    /// Every class, for the property and the census.
    static let labels = [
        loneReturn, returnAndFeed, mark, markedLines, oneMark, wideEnd, emptyLastLine, otherLines
    ] + Kind.allCases.map(\.label)

    /// The classes `drawn` is in.
    static func labels(of drawn: Drawn) -> [String] {
        let anchors = drawn.files.map { ByteAnchor($0.bytes) }
        let classes = [
            (anchors.contains { hasReturn(in: $0, beforeFeed: false) }, loneReturn),
            (anchors.contains { hasReturn(in: $0, beforeFeed: true) }, returnAndFeed),
            (anchors.contains(where: \.hasByteOrderMark), mark),
            (anchors.contains { $0.hasByteOrderMark && $0.lineStarts.count > 1 }, markedLines),
            (Set(anchors.map(\.hasByteOrderMark)).count > 1, oneMark),
            (anchors.contains(where: hasWideEnd), wideEnd),
            (anchors.contains { $0.lineStarts.count > 1 && $0.lineStarts.last == $0.bytes.count }, emptyLastLine),
            (Set(anchors.map(\.lineStarts)).count > 1, otherLines)
        ]
        return classes.filter(\.0).map(\.1) + [drawn.question.kind.label]
    }

    /// Whether `anchor`'s bytes hold a CR with an LF after it, or, when
    /// `beforeFeed` is unset, one without.
    private static func hasReturn(in anchor: ByteAnchor, beforeFeed: Bool) -> Bool {
        let bytes = anchor.bytes
        return bytes.indices.contains { index in
            let isBeforeFeed = index + 1 < bytes.count && bytes[index + 1] == ByteAnchor.lineFeed
            return bytes[index] == ByteAnchor.carriageReturn && isBeforeFeed == beforeFeed
        }
    }

    /// Whether a line of `anchor`'s text ends, before its break or at the
    /// file's end, in a scalar of several bytes.
    private static func hasWideEnd(_ anchor: ByteAnchor) -> Bool {
        let bytes = anchor.bytes
        return bytes.indices.contains { index in
            let isEnd = index + 1 == bytes.count
                || [ByteAnchor.lineFeed, ByteAnchor.carriageReturn].contains(bytes[index + 1])
            return isEnd && bytes[index] & ByteAnchor.continuationMask == ByteAnchor.continuationBits
        }
    }
}
