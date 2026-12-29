import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the generator of offset texts draws (M7b PBT round 2): from
/// a fixed seed, a thousand draws reach each class `TreeOffsetsPBT`
/// requires an exact number of times, each question is out of range in the
/// one way its kind says, and every text is read as it was written. The
/// counts hold under this engine's generator code.
@Suite("Offset text generator")
struct OffsetTextGenTests {
    /// The draws each test makes.
    static let draws = 1_000
    /// The attempts allowed a draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// How many of the thousand draws reach each class.
    static let census: [String: Int] = [
        OffsetTextGen.loneReturn: 716,
        OffsetTextGen.returnAndFeed: 786,
        OffsetTextGen.mark: 743,
        OffsetTextGen.markedLines: 636,
        OffsetTextGen.oneMark: 476,
        OffsetTextGen.wideEnd: 720,
        OffsetTextGen.emptyLastLine: 586,
        OffsetTextGen.otherLines: 957,
        OffsetTextGen.Kind.columnPastEnd.label: 142,
        OffsetTextGen.Kind.lineBelowOne.label: 137,
        OffsetTextGen.Kind.linePastEnd.label: 143,
        OffsetTextGen.Kind.negativeOffset.label: 145,
        OffsetTextGen.Kind.offsetPastEnd.label: 143,
        OffsetTextGen.Kind.unknownFile.label: 138,
        OffsetTextGen.Kind.zeroColumn.label: 152
    ]

    /// The column of the last offset of `line` in `anchor`: its break's
    /// last byte, or the file's end.
    private static func lastColumn(of line: Int, in anchor: ByteAnchor) -> Int {
        let next = line < anchor.lineStarts.count ? anchor.lineStarts[line] : anchor.bytes.count + 1
        return anchor.position(of: next - 1).column
    }

    @Test("a thousand draws from the census seed reach each class an exact number of times")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            for label in OffsetTextGen.labels(of: try OffsetTextGen.drawn.run(using: &random, limit: Self.attempts)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
        #expect(Set(counts.keys) == Set(OffsetTextGen.labels))
    }

    @Test("a question is out of range in the one way its kind says, and by no more than the farthest")
    func questions() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let drawn = try OffsetTextGen.drawn.run(using: &random, limit: Self.attempts)
            let question = drawn.question
            let file = drawn.files.first { $0.path == question.path }
            let anchor = ByteAnchor((file ?? drawn.files[0]).bytes)
            let line = question.position.line
            let isLine = (1...anchor.lineStarts.count).contains(line)
            let isColumn = isLine == false
                || (1...Self.lastColumn(of: line, in: anchor)).contains(question.position.column)
            let isOffset = (0...anchor.bytes.count).contains(question.offset)
            let outside = [file == nil, isLine == false, isColumn == false, isOffset == false]

            // An unknown file's place is one of a drawn file, maybe the
            // other, so only its path is judged.
            let expected: [Bool] = switch question.kind {
            case .unknownFile:
                [true] + outside.dropFirst()

            case .lineBelowOne, .linePastEnd:
                [false, true, false, false]

            case .columnPastEnd, .zeroColumn:
                [false, false, true, false]

            case .negativeOffset, .offsetPastEnd:
                [false, false, false, true]
            }
            #expect(outside == expected, "\(drawn.testDescription)")
            #expect(abs(question.position.line) <= OffsetTextGen.farthest + anchor.lineStarts.count)
        }
    }

    @Test("every text is decoded as it was written, its mark taken off")
    func decoding() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            for file in try OffsetTextGen.drawn.run(using: &random, limit: Self.attempts).files {
                let parsed = ParsedFileHarness.decoded(Data(file.bytes), path: file.path)

                #expect(parsed.map { Array($0.source.utf8) } == Array(file.text.utf8))
                #expect(parsed?.hasByteOrderMark == file.isMarked)
            }
        }
    }
}
