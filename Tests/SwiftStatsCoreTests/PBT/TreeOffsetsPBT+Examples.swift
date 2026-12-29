//
//  TreeOffsetsPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the tree offsets' property, each calling its check:
//  a CR LF on a marked first line, an empty last line, and a column past
//  its line's end, which is counted on and not nil.
//

@testable import SwiftStatsCore
import Testing

/// The tree offsets' named examples.
extension TreeOffsetsPBT {
    /// How far past its line the examples' question goes.
    private static let past = 2

    /// `TreeOffsets`' answers, for the examples and the meta-tests.
    static func lookup(_ offsets: TreeOffsets) -> Lookup {
        Lookup(
            position: { offsets.position(ofOffset: $0, in: $1) },
            offset: { offsets.offset(of: $0, in: $1) },
            line: { offsets.line(of: $0, in: $1) },
            range: { offsets.range(of: $0, in: $1) }
        )
    }

    /// Two files, `One.swift` of `pieces`, marked when `isMarked`, and
    /// `Two.swift` unmarked and of one line, asked of the first a column
    /// two past the end of its last line.
    static func example(_ pieces: [String], isMarked: Bool) -> OffsetTextGen.Drawn {
        let file = OffsetTextGen.File(path: OffsetTextGen.paths[0], pieces: pieces, isMarked: isMarked)
        let other = OffsetTextGen.File(path: OffsetTextGen.paths[1], pieces: ["a"], isMarked: false)
        let draft = OffsetTextGen.QuestionDraft(
            kind: .columnPastEnd,
            isSecond: false,
            place: ByteAnchor(file.bytes).bytes.count,
            distance: past
        )
        return OffsetTextGen.Drawn(files: [file, other], question: OffsetTextGen.question(draft, of: file))
    }

    @Test("after a byte order mark a CR LF is one break, and only line 1's columns count the mark")
    func crlfAfterMark() {
        let drawn = Self.example(["a", "\r\n", "b"], isMarked: true)
        let parsed = Self.parsed(drawn)
        let offsets = TreeOffsets(parsed)
        let path = OffsetTextGen.paths[0]

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: Self.lookup(offsets)), of: drawn, parsed: parsed))
        // `a`, CR, LF, `b` and the end.
        #expect((0...4).map { offsets.position(ofOffset: $0, in: path) } == [
            SourcePosition(line: 1, column: 4), SourcePosition(line: 1, column: 5), SourcePosition(line: 1, column: 6),
            SourcePosition(line: 2, column: 1), SourcePosition(line: 2, column: 2)
        ])
    }

    @Test("a file that ends in a break has an empty last line, which holds the file's end")
    func emptyLastLine() {
        let drawn = Self.example(["a", "\r"], isMarked: false)
        let parsed = Self.parsed(drawn)
        let offsets = TreeOffsets(parsed)
        let path = OffsetTextGen.paths[0]
        let end = SourcePosition(line: 2, column: 1)

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: Self.lookup(offsets)), of: drawn, parsed: parsed))
        #expect(offsets.position(ofOffset: 2, in: path) == end)
        #expect(offsets.offset(of: end, in: path) == 2)
        #expect(offsets.offset(of: SourcePosition(line: 3, column: 1), in: path) == nil)
    }

    @Test("a column past its line's end is counted on from the line's start and isn't nil")
    func columnPastLineEndIsNotNil() {
        let drawn = Self.example(["a", "\n", "b"], isMarked: false)
        let parsed = Self.parsed(drawn)
        let offsets = TreeOffsets(parsed)
        let path = OffsetTextGen.paths[0]

        #expect(Self.checkOffsets(Self.reading(of: drawn, by: Self.lookup(offsets)), of: drawn, parsed: parsed))
        // Line 1 is `a` and its break; column 4 would be on line 2.
        #expect(offsets.offset(of: SourcePosition(line: 1, column: 4), in: path) == 3)
        #expect(offsets.offset(of: SourcePosition(line: 2, column: 9), in: path) == 10)
    }
}
