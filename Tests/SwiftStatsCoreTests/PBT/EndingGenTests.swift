import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.8 draws (design §3, D14): every LF gets a CR before it unless
/// it has one, or becomes a lone CR; hunks lie on the file's lines in
/// order, apart, removing the file's own lines; the diff ends the file's
/// changed lines as asked and every header in LF; a cut file ends at its
/// closing line, with git's note when its last line is removed; and, from
/// a fixed seed, P4.8's cases reach each class an exact number of times. The counts hold under this engine's
/// generator code, this standard library, these fixtures and this
/// collector; a change to any of them, or to a range in `EndingGen`,
/// redraws them.
@Suite("CRLF conversion generator")
struct EndingGenTests {
    /// The cases `endingClasses` draws: fewer than design D14's thousand, which
    /// took 4.0 s serially (load average 4.5 to 3.4), since history parses and
    /// collects each draw's file. Run alone, which pays the fixture corpus's
    /// one-time load (about 0.25 s), a hundred and thirty-five take 0.878 s and
    /// a hundred and forty 0.902 s (medians of three and nine runs,
    /// load average 2.8 to 5.7), so this is the largest multiple of five whose
    /// median is within 0.9 s, which leaves a tenth of a generator meta-test's
    /// 1 s for load and noise.
    static let draws = 135

    @Test("an LF gets a CR before it unless it has one, or becomes a lone CR, and nothing else changes")
    func crlfCopy() {
        #expect(EndingGen.crlf(Array("a\nb\r\n\nc".utf8)) == Array("a\r\nb\r\n\r\nc".utf8))
        #expect(EndingGen.crlf([]).isEmpty)
        #expect(EndingGen.carriageReturns(Array("a\nb\r\n\nc".utf8)) == Array("a\rb\r\rc".utf8))
        #expect(EndingGen.carriageReturns([]).isEmpty)
    }

    @Test("hunks lie in order a line apart, remove the file's own lines, and the first is moved onto a short file")
    func hunkLayout() throws {
        let source = try FunctionIdentityPBT.corpusSource(FunctionIdentityPBT.endingSource)
        let runs = [
            EndingRun(gap: 0, removed: 0, added: 0), EndingRun(gap: 0, removed: 3, added: 2),
            EndingRun(gap: 0, removed: 3, added: 0), EndingRun(gap: 0, removed: 1, added: 1)
        ]
        let lines = (1...EndingGen.lineCount(of: source)).map { EndingGen.line($0, of: source) }
        let hunks = EndingGen.hunks(of: lines, runs: runs)
        let late = EndingGen.hunks(of: lines, runs: [EndingRun(gap: 12, removed: 2, added: 1)])

        #expect(EndingGen.lineCount(of: source) == 8)
        #expect(hunks.map(\.start) == [1, 2, 6])
        #expect(hunks.map(\.count) == [0, 3, 3])
        #expect(hunks.map(\.newCount) == [1, 2, 0])
        #expect(hunks[1].removed.first == Array("    let first = 1".utf8))
        #expect(hunks[1].added.first == Array("    let first = 1 // pbt".utf8))
        #expect(hunks[2].removed.last == Array("}".utf8))
        #expect(late.map(\.start) == [8])
        #expect(late.map(\.count) == [1])
    }

    @Test("the diff ends the file's changed lines as asked and every header in LF, the second file last")
    func diffEndings() throws {
        let source = try FunctionIdentityPBT.corpusSource(FunctionIdentityPBT.endingSource)
        let ending = EndingCase(source: source, fileIndex: 0, cut: nil, runs: [EndingRun(gap: 1, removed: 1, added: 1)])
        let crlf = ending.diff(.carriageReturnLineFeed).lines
        let plain = ending.diff(.lineFeed).lines
        let carriageReturn = UInt8(ascii: "\r")
        let trimmed = crlf.map { $0.bytes.last == carriageReturn ? Array($0.bytes.dropLast()) : $0.bytes }

        #expect(trimmed == plain.map(\.bytes))
        #expect(crlf.filter { $0.bytes.last == carriageReturn }.count == 4)
        #expect(plain.allSatisfy { $0.bytes.last != carriageReturn })
        #expect(crlf.last?.role == .changed(file: 1, endsInCR: true))
    }

    @Test("a cut file ends at its line with no break, and git notes it only when a hunk removes that line")
    func cutFile() throws {
        let source = try FunctionIdentityPBT.corpusSource(FunctionIdentityPBT.endingSource)
        let kept = EndingCase(source: source, fileIndex: 0, cut: 4, runs: [EndingRun(gap: 1, removed: 1, added: 1)])
        let removed = EndingCase(source: source, fileIndex: 0, cut: 4, runs: [EndingRun(gap: 4, removed: 1, added: 0)])
        let whole = EndingCase(source: source, fileIndex: 0, cut: nil, runs: [EndingRun(gap: 7, removed: 1, added: 0)])
        let note = Array(DiffDraft.noNewline.utf8)

        #expect(kept.lineFeed == Array(FunctionIdentityPBT.endingSource.utf8.prefix(86)))
        #expect(kept.lines.count == 5)
        #expect(kept.lines.last == Array("}".utf8))
        #expect(kept.carriageReturns.last == UInt8(ascii: "}"))
        #expect(kept.diff(.lineFeed).lines.contains { $0.bytes == note } == false)
        #expect(removed.hunks.map(\.start) == [5])
        #expect(removed.diff(.lineFeed).lines.contains { $0.bytes == note })
        #expect(whole.lines.count == 8)
        #expect(whole.diff(.lineFeed).lines.contains { $0.bytes == note } == false)
    }

    @Test("a function's braces around three distinct lines make a file bodied, not a type's; a comment there commented")
    func bodiedFiles() throws {
        let texts = [
            FunctionIdentityPBT.endingSource,
            "struct Shelf {\n    var first = 1\n    var second = 2\n    var third = 3\n}\n",
            "func run() {\n    step()\n    // a note\n    step()\n\n    step()\n}\n",
            "func run() {\n    one()\n    two()\n    three()\n}\n",
            "func run() {\n    one()\n    // a note\n    two()\n    three()\n}\n"
        ]
        let corpus = try texts.map { try FunctionIdentityPBT.corpusSource($0) }

        #expect(EndingGen.bodied(in: corpus) == [0, 3, 4])
        #expect(corpus.map { EndingGen.spans(of: $0).map(\.close) } == [[4], [], [], [4], [5]])
        let commented = corpus.map { EndingGen.holdsComment($0, in: EndingGen.spans(of: $0)) }
        let lean = corpus.map { EndingGen.holdsLeanBody($0, in: EndingGen.spans(of: $0)) }
        #expect(commented == [false, false, false, false, true])
        #expect(lean == [true, false, false, true, true])
    }

    /// The fixtures hold no multi-line string literal and no CR, so P4.8's
    /// examples carry those classes.
    @Test("a hundred and thirty-five CRLF cases reach each class of P4.8 an exact number of times")
    func endingClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = EndingGen.cases(in: corpus)
        for _ in 0..<Self.draws {
            let ending = try generator.run(using: &random, limit: 1)
            let stored = try #require(FunctionIdentityPBT.historyFile(ending.lineFeed, path: ending.path))
            for label in FunctionIdentityPBT.endingLabels(of: ending, stored: stored) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a body of exactly the fewest lines": 27,
            "a body on a last line with no line break": 59,
            "a file cut after a closing line": 62,
            "a file with body lines": 109,
            "a hunk adding lines alone": 59,
            "a hunk removing several lines": 95,
            "a hunk removing the file's last line": 18,
            "a line comment in a body": 51,
            "several hunks of the file": 92
        ])
    }
}
