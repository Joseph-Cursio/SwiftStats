import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Properties of `TreeOffsets`, which turns SwiftStats' positions into
/// byte offsets of the parsed trees and back (M7b design §3.9; M7b PBT
/// round 2), over two files of short texts with every kind of line
/// break, each decoded as a scan decodes it (`OffsetTextGen`,
/// `ParsedFileHarness`). At every offset of both files its answers are
/// swift-syntax's own converter's, and a question out of range gets nil
/// only where the doc comments say so. The names read from a tree
/// (`TreeOffsets+Names.swift`) have their examples in
/// `SyntaxTypeJoinTests+EscapedNames.swift`. Examples are in `+Examples`
/// and the planted defects' meta-tests in `+Defects`.
@Suite("Tree offsets: properties", .tags(.pbt))
struct TreeOffsetsPBT {
    /// The four answers under test, as functions, so that a planted
    /// defect's answers can be read the same way.
    struct Lookup {
        /// `position(ofOffset:in:)`.
        let position: (Int, String) -> SourcePosition?
        /// `offset(of:in:)`.
        let offset: (SourcePosition, String) -> Int?
        /// `line(of:in:)`.
        let line: (Int, String) -> Int?
        /// `range(of:in:)`.
        let range: (SourceSpan, String) -> Range<Int>?
    }

    /// What was answered for one file, an entry for each offset from 0 to
    /// its length.
    struct FileReading {
        /// Each offset's position.
        let positions: [SourcePosition?]
        /// Each position's offset.
        let offsets: [Int?]
        /// Each offset's line.
        let lines: [Int?]
        /// The range of the span at each position alone.
        let single: [Range<Int>?]
        /// The range of the span from each position to the file's end.
        let toEnd: [Range<Int>?]
    }

    /// What was answered for a draw.
    struct Reading {
        /// The answers for each file, in order.
        let files: [FileReading]
        /// The offset of the question's position.
        let offset: Int?
        /// The position of its offset.
        let position: SourcePosition?
        /// The line of its offset.
        let line: Int?
        /// The range of the span that starts at the question's position.
        let from: Range<Int>?
        /// The range of the span that ends there.
        let upTo: Range<Int>?
    }

    /// The base runs. The rarest required class, a question about a line
    /// below 1, comes in 137 of `OffsetTextGenTests`' 1,000 draws. With the
    /// margin of a half that asks for ln(10^-6) / ln(1 - 0.137 / 1.5), 145
    /// runs. A run costs about a millisecond, so there are seven times as
    /// many.
    static let offsetRuns = 1_000

    /// The first position of every file without a mark.
    static let start = SourcePosition(line: 1, column: 1)

    /// The two files of `drawn`, decoded as a scan decodes them.
    static func parsed(_ drawn: OffsetTextGen.Drawn) -> [ParsedFile] {
        drawn.files.compactMap { ParsedFileHarness.decoded(Data($0.bytes), path: $0.path) }
    }

    /// What `lookup` answers for `drawn`: at the positions `ByteAnchor`
    /// gives each offset, and for the question.
    static func reading(of drawn: OffsetTextGen.Drawn, by lookup: Lookup) -> Reading {
        let files = drawn.files.map { file in
            let anchor = ByteAnchor(file.bytes)
            let offsets = Array(0...anchor.bytes.count)
            let places = offsets.map(anchor.position)
            let end = anchor.position(of: anchor.bytes.count)
            return FileReading(
                positions: offsets.map { lookup.position($0, file.path) },
                offsets: places.map { lookup.offset($0, file.path) },
                lines: offsets.map { lookup.line($0, file.path) },
                single: places.map { lookup.range(SourceSpan(start: $0, end: $0), file.path) },
                toEnd: places.map { lookup.range(SourceSpan(start: $0, end: end), file.path) }
            )
        }
        let question = drawn.question
        return Reading(
            files: files,
            offset: lookup.offset(question.position, question.path),
            position: lookup.position(question.offset, question.path),
            line: lookup.line(question.offset, question.path),
            from: lookup.range(SourceSpan(start: question.position, end: start), question.path),
            upTo: lookup.range(SourceSpan(start: start, end: question.position), question.path)
        )
    }

    /// The first place where `found` isn't `expected`, for a report, or
    /// nil when they are equal.
    static func firstDifference<Value: Equatable>(_ found: [Value?], _ expected: [Value]) -> String? {
        guard found.count == expected.count else {
            return "\(found.count) answers for \(expected.count) offsets"
        }
        return expected.indices.first { found[$0] != expected[$0] }.map { index in
            "at \(index) \(found[index].map { "\($0)" } ?? "nil"), not \(expected[index])"
        }
    }

    /// The laws of one file, `parsed` as decoded and `file` as drawn, each
    /// with what breaks it. The converter reads the tree, whose offsets
    /// don't count the mark, so 3 is added on line 1 of a marked file.
    static func laws(
        of reading: FileReading,
        file: OffsetTextGen.File,
        parsed: ParsedFile
    ) -> [(holds: Bool, law: String)] {
        let anchor = ByteAnchor(file.bytes)
        let converter = SourceLocationConverter(fileName: file.path, tree: parsed.tree)
        let offsets = Array(0...anchor.bytes.count)
        let expected = offsets.map { offset in
            let place = converter.location(for: AbsolutePosition(utf8Offset: offset))
            let shift = place.line == 1 && file.isMarked ? ByteAnchor.byteOrderMark.count : 0
            return SourcePosition(line: place.line, column: place.column + shift)
        }
        let differences = [
            ("reads other positions from the bytes than swift-syntax does", firstDifference(
                offsets.map(anchor.position),
                expected
            )),
            ("gives an offset another position than swift-syntax", firstDifference(reading.positions, expected)),
            ("leads a position to another offset", firstDifference(reading.offsets, offsets)),
            ("gives an offset another line", firstDifference(reading.lines, expected.map(\.line))),
            ("gives one byte another range", firstDifference(reading.single, offsets.map { $0..<$0 + 1 })),
            ("runs to the file's end otherwise", firstDifference(
                reading.toEnd,
                offsets.map { $0..<anchor.bytes.count + 1 }
            ))
        ]
        return differences.map { law, difference in
            (difference == nil, "\(law) in \(file.path): \(difference ?? "")")
        }
    }

    /// The laws of the question. In range, or out of it only by its
    /// column, a position's offset is its line's start and its column less
    /// one, less the mark's 3 bytes on line 1; an offset past the end is on
    /// the last line. A span runs to one past its last byte, wherever that
    /// lies, and is empty when it ends before it starts; its other end here
    /// is line 1, column 1, 3 bytes before the text in a marked file.
    static func questionLaws(of reading: Reading, drawn: OffsetTextGen.Drawn) -> [(holds: Bool, law: String)] {
        let question = drawn.question
        let anchor = drawn.files.first { $0.path == question.path }.map { ByteAnchor($0.bytes) }
        let line = question.position.line
        let offset = anchor.flatMap { file -> Int? in
            guard file.lineStarts.indices.contains(line - 1) else {
                return nil
            }
            return file.lineStarts[line - 1] + question.position.column - 1 - (line == 1 ? file.markLength : 0)
        }
        let begin = anchor.map { -$0.markLength }
        let span = { (first: Int?, last: Int?) -> Range<Int>? in
            guard let first, let last else {
                return nil
            }
            return first..<max(first, last + 1)
        }
        let from = span(offset, begin)
        let upTo = span(begin, offset)
        let position = question.offset < 0 ? nil : anchor?.position(of: question.offset)
        // No line starts at or before a negative offset.
        let held = anchor.map { file in file.lineStarts.count { $0 <= question.offset } }
        let told = { (value: Any?) in value.map { "\($0)" } ?? "nil" }
        return [
            (reading.offset == offset, "asked for an offset gives \(told(reading.offset)), not \(told(offset))"),
            (
                reading.position == position,
                "asked for a position gives \(told(reading.position)), not \(told(position))"
            ),
            (reading.line == held, "asked for a line gives \(told(reading.line)), not \(told(held))"),
            (reading.from == from, "gives a span from there \(told(reading.from)), not \(told(from))"),
            (reading.upTo == upTo, "gives a span up to there \(told(reading.upTo)), not \(told(upTo))")
        ]
    }

    /// Whether `reading`, the answers for `drawn` whose files decode to
    /// `parsed`, keeps every law. Records an issue for each that fails.
    static func checkOffsets(
        _ reading: Reading,
        of drawn: OffsetTextGen.Drawn,
        parsed: [ParsedFile]
    ) -> Bool {
        guard parsed.map(\.path) == drawn.files.map(\.path) else {
            Issue.record("a drawn file didn't decode")
            return false
        }
        let files = drawn.files.indices.flatMap { index in
            laws(of: reading.files[index], file: drawn.files[index], parsed: parsed[index])
        }
        return FunctionIdentityPBT.holds(
            files + questionLaws(of: reading, drawn: drawn),
            subject: "reading the tree offsets"
        )
    }

    /// Invariant: at every offset of a file, its end included, the position
    /// is the one swift-syntax's converter gives, with a byte order mark's
    /// 3 bytes on line 1; that position leads back to the offset; the line
    /// is the position's; a span covers the bytes from its first to one
    /// past its last. Out of range, a position has no offset exactly when
    /// its file wasn't parsed or its line isn't one of the file's; an
    /// offset has no position exactly when its file wasn't parsed or it is
    /// negative; a span has no range exactly when an end has no offset, and
    /// one that goes past the file still runs to one past its last byte.
    /// Why it holds: M7b design §3.9, and `TreeOffsets`' header and doc
    /// comments ("what `SourceLocationConverter.position(ofLine:column:)`
    /// gives"; "nil for a file not parsed or a line past its end"; "nil for
    /// a file not parsed or a negative offset").
    /// Why it might not: a column past its line's end, or below 1, is
    /// counted on from the line's start, where the converter stops at the
    /// line's end; the law says so. A negative offset has line 0, which no
    /// comment promises. Forced bound: a question goes at most 2^20 out of
    /// range, since a column near `Int.max` overflows. A span's end never
    /// comes before its start, but for the question's.
    /// Oracle: reference (swift-syntax's `SourceLocationConverter` over the
    /// same tree, and `ByteAnchor`, a port of the M6 checker's reading of
    /// the bytes); shares: the parse; planted defects: a CR LF read as two
    /// breaks, the mark counted on every line and a span cut at the file's
    /// end (meta-tests), a CR that is no break, a position without the mark,
    /// a line that starts one byte late, and one file's lines used for both.
    /// Tier: Strict (stop-ship).
    @Test(
        "every offset of a file has swift-syntax's position and leads back, and only what a file lacks gives nil",
        .timeLimit(PBTBudget.timeLimit)
    )
    func offsetsAreSwiftSyntaxs() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.offsetRuns), input: OffsetTextGen.drawn) { drawn in
            PBTTrace.note(drawn)
            OffsetTextGen.labels(of: drawn).forEach(tally.fire)
            let parsed = Self.parsed(drawn)
            let offsets = TreeOffsets(parsed)
            let reading = Self.reading(of: drawn, by: Lookup(
                position: { offsets.position(ofOffset: $0, in: $1) },
                offset: { offsets.offset(of: $0, in: $1) },
                line: { offsets.line(of: $0, in: $1) },
                range: { offsets.range(of: $0, in: $1) }
            ))
            if Self.checkOffsets(reading, of: drawn, parsed: parsed) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(OffsetTextGen.labels, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
