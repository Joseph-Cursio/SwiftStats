//
//  OffsetTextGen.swift
//  SwiftStatsCoreTests
//
//  Two files' texts and a question about them, for the property of
//  `TreeOffsets` (M7b PBT round 2). A text is a list of pieces
//  joined: line breaks of the three kinds, words, scalars of two to four
//  bytes, a combining mark, what looks like a break and isn't one (U+2028,
//  a vertical tab, a form feed, NUL), strings and comments left open,
//  `#if` lines and braces. Each file has its own byte order mark or none.
//  The question asks for something out of range, in one of seven ways.
//
//  A CR piece before an LF piece is a CR LF, so the labels read the joined
//  bytes, never the pieces. The files are drawn alone, so a text can be
//  empty or end in the middle of a token.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Draws two files' texts and a question out of range.
enum OffsetTextGen {
    /// How a question is out of range.
    enum Kind: CaseIterable, Sendable {
        /// A column past the line's end.
        case columnPastEnd
        /// A line below 1.
        case lineBelowOne
        /// A line past the last.
        case linePastEnd
        /// An offset below 0.
        case negativeOffset
        /// An offset past the end of the file.
        case offsetPastEnd
        /// A file that wasn't parsed.
        case unknownFile
        /// A column below 1.
        case zeroColumn

        /// What a tally calls the kind.
        var label: String {
            switch self {
            case .columnPastEnd:
                "a column past the line's end"

            case .lineBelowOne:
                "a line below 1"

            case .linePastEnd:
                "a line past the last"

            case .negativeOffset:
                "a negative offset"

            case .offsetPastEnd:
                "an offset past the end"

            case .unknownFile:
                "an unknown file"

            case .zeroColumn:
                "a column below 1"
            }
        }
    }

    /// One file: the pieces of its text, and whether its bytes start with a
    /// byte order mark.
    struct File: Sendable {
        /// Its path.
        let path: String
        /// The pieces its text is made of.
        let pieces: [String]
        /// Whether a byte order mark comes before the text.
        let isMarked: Bool

        /// The text, without the mark.
        var text: String {
            pieces.joined()
        }

        /// The bytes as stored.
        var bytes: [UInt8] {
            (isMarked ? ByteAnchor.byteOrderMark : []) + Array(text.utf8)
        }
    }

    /// A question: a position, an offset and a file, one of them out of
    /// range.
    struct Question: Sendable {
        /// How it is out of range.
        let kind: Kind
        /// The position asked about.
        let position: SourcePosition
        /// The offset asked about.
        let offset: Int
        /// The file asked about.
        let path: String
    }

    /// The decisions a question is made of.
    struct QuestionDraft: Sendable {
        /// How it is out of range.
        let kind: Kind
        /// Whether it is about the second file.
        let isSecond: Bool
        /// Which offset of the file it starts from, modulo their number.
        let place: Int
        /// How far out of range it goes, from 1.
        let distance: Int
    }

    /// The property's input: two files and a question.
    struct Drawn: Sendable, CustomTestStringConvertible {
        /// The two files, `One.swift` first.
        let files: [File]
        /// The question about one of them.
        let question: Question

        /// Each file's mark and text, then the question, in ASCII.
        var testDescription: String {
            let rows = files.map { file in
                "\(file.path): \(file.isMarked ? "marked, " : "")\(file.text.debugDescription)"
            }
            let asked = "asked of \(question.path) (\(question.kind.label)): line \(question.position.line), "
                + "column \(question.position.column), offset \(question.offset)"
            return PBTTrace.ascii((rows + [asked]).joined(separator: "\n"))
        }
    }

    /// The two files' paths.
    static let paths = ["One.swift", "Two.swift"]
    /// The path of no file.
    static let unknownPath = "Three.swift"

    /// The three line breaks. The CR LF of two pieces adds to the last.
    static let breaks = ["\n", "\r", "\r\n"]
    /// Words and spaces that make some tokens.
    static let words = ["a", " ", "let b = 1", "\t"]
    /// Scalars of two, three and four bytes, and a combining mark, which
    /// joins the character before it.
    static let wide = ["\u{E9}", "\u{540D}", "\u{1F600}", "\u{301}"]
    /// Scalars that look like a break to some readers and aren't one here.
    static let falseBreaks = ["\u{2028}", "\u{B}", "\u{C}", "\0"]
    /// What opens or closes something: strings and comments left open, a
    /// line comment, `#if` lines and braces.
    static let openers = ["\"open", "\"\"\"", "/* open", "*/", "// note", "#if A", "#endif", "{", "}"]

    /// The weight of a break: the texts are about their lines (assumed).
    static let breakWeight = 4.0
    /// The weight of a word.
    static let wordWeight = 2.0
    /// The weight of a scalar of several bytes: often enough that one
    /// stands at a line's end in most runs.
    static let wideWeight = 2.0
    /// The weight of a false break.
    static let falseBreakWeight = 1.0
    /// The weight of an opener.
    static let openerWeight = 1.5
    /// How many pieces a text has (assumed: enough for several lines, few
    /// enough to read).
    static let pieceCount = 0...12
    /// How often a file has a byte order mark.
    static let markRate: Float = 0.5
    /// The largest place drawn; taken modulo the file's offsets.
    static let largestPlace = 1_023
    /// The farthest out of range a question goes. Forced: the product adds
    /// a line's start to a column, which overflows near `Int.max`, and no
    /// index holds such a column.
    static let farthest = 1 << 20
    /// The weight of a question just out of range, where a bound off by one
    /// shows.
    static let nearWeight = 2.0
    /// The weight of a question anywhere up to `farthest`.
    static let farWeight = 1.0

    /// One piece of a text.
    static let piece = Gen.frequency(
        (breakWeight, Pick.element(of: breaks)),
        (wordWeight, Pick.element(of: words)),
        (wideWeight, Pick.element(of: wide)),
        (falseBreakWeight, Pick.element(of: falseBreaks)),
        (openerWeight, Pick.element(of: openers))
    )

    /// One file's pieces and its mark.
    static let content = zip(piece.array(of: pieceCount), Gen.bool(markRate))

    /// How far out of range a question goes.
    static let distance = Gen.frequency(
        (nearWeight, Gen<Int>.value(in: 1...1)),
        (farWeight, Gen<Int>.value(in: 1...farthest))
    )

    /// A question's decisions, each kind equally likely.
    static let questionDraft = zip(
        Pick.element(of: Kind.allCases),
        Gen.bool(),
        Gen<Int>.value(in: 0...largestPlace),
        distance
    )
    .map { kind, isSecond, place, distance in
        QuestionDraft(kind: kind, isSecond: isSecond, place: place, distance: distance)
    }

    /// The input: two files and a question.
    static let drawn = zip(content, content, questionDraft).map { first, second, draft in
        let files = zip(paths, [first, second]).map { path, content in
            File(path: path, pieces: content.0, isMarked: content.1)
        }
        return Drawn(files: files, question: question(draft, of: files[draft.isSecond ? 1 : 0]))
    }

    /// The question `draft` asks of `file`: a place in the file, with the
    /// one part `draft.kind` names moved out of range.
    static func question(_ draft: QuestionDraft, of file: File) -> Question {
        let anchor = ByteAnchor(file.bytes)
        let offset = draft.place % (anchor.bytes.count + 1)
        let place = anchor.position(of: offset)
        let nextStart = place.line < anchor.lineStarts.count ? anchor.lineStarts[place.line] : anchor.bytes.count + 1
        // The column of the line's last offset: its break, or the file's end.
        let last = anchor.position(of: nextStart - 1).column
        let below = 1 - draft.distance
        let line = switch draft.kind {
        case .lineBelowOne:
            below

        case .linePastEnd:
            anchor.lineStarts.count + draft.distance

        case .columnPastEnd, .negativeOffset, .offsetPastEnd, .unknownFile, .zeroColumn:
            place.line
        }
        let column = switch draft.kind {
        case .columnPastEnd:
            last + draft.distance

        case .zeroColumn:
            below

        case .lineBelowOne, .linePastEnd, .negativeOffset, .offsetPastEnd, .unknownFile:
            place.column
        }
        let asked = switch draft.kind {
        case .negativeOffset:
            -draft.distance

        case .offsetPastEnd:
            anchor.bytes.count + draft.distance

        case .columnPastEnd, .lineBelowOne, .linePastEnd, .unknownFile, .zeroColumn:
            offset
        }
        return Question(
            kind: draft.kind,
            position: SourcePosition(line: line, column: column),
            offset: asked,
            path: draft.kind == .unknownFile ? unknownPath : file.path
        )
    }
}
