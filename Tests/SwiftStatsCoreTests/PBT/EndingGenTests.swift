//
//  EndingGenTests.swift
//  SwiftStatsCoreTests
//
//  What P4.8 draws (design §3, D14): the CR LF copy of a file, the hunks
//  a case lays on its lines and the diff written from them; and, from a
//  fixed seed, how often P4.8's cases reach each class.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.8 draws (design §3, D14): every LF gets a CR before it unless
/// it has one; hunks lie on the file's lines in order, apart, removing the
/// file's own lines; the diff ends the file's changed lines as asked and
/// every header in LF; and, from a fixed seed, P4.8's cases reach each
/// class an exact number of times. The counts hold under this engine's
/// generator code, this standard library, these fixtures and this
/// collector; a change to any of them, or to a range in `EndingGen`,
/// redraws them.
@Suite("CRLF conversion generator")
struct EndingGenTests {
    @Test("an LF gets a CR before it unless it has one, and nothing else changes")
    func crlfCopy() {
        #expect(EndingGen.crlf(Array("a\nb\r\n\nc".utf8)) == Array("a\r\nb\r\n\r\nc".utf8))
        #expect(EndingGen.crlf([]).isEmpty)
    }

    @Test("hunks lie in order a line apart, remove the file's own lines, and the first is moved onto a short file")
    func hunkLayout() throws {
        let source = try FunctionIdentityPBT.corpusSource(FunctionIdentityPBT.endingSource)
        let runs = [
            EndingRun(gap: 0, removed: 0, added: 0), EndingRun(gap: 0, removed: 3, added: 2),
            EndingRun(gap: 0, removed: 3, added: 0), EndingRun(gap: 0, removed: 1, added: 1)
        ]
        let hunks = EndingGen.hunks(of: source, runs: runs)
        let late = EndingGen.hunks(of: source, runs: [EndingRun(gap: 12, removed: 2, added: 1)])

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
        let ending = EndingCase(source: source, fileIndex: 0, runs: [EndingRun(gap: 1, removed: 1, added: 1)])
        let crlf = ending.diff(.carriageReturnLineFeed).lines
        let plain = ending.diff(.lineFeed).lines
        let carriageReturn = UInt8(ascii: "\r")
        let trimmed = crlf.map { $0.bytes.last == carriageReturn ? Array($0.bytes.dropLast()) : $0.bytes }

        #expect(trimmed == plain.map(\.bytes))
        #expect(crlf.filter { $0.bytes.last == carriageReturn }.count == 4)
        #expect(plain.allSatisfy { $0.bytes.last != carriageReturn })
        #expect(crlf.last?.role == .changed(file: 1, endsInCR: true))
    }

    @Test("a file counts as bodied by a function's braces around three distinct lines, never by a type's")
    func bodiedFiles() throws {
        let texts = [
            FunctionIdentityPBT.endingSource,
            "struct Shelf {\n    var first = 1\n    var second = 2\n    var third = 3\n}\n",
            "func run() {\n    step()\n    // a note\n    step()\n\n    step()\n}\n",
            "func run() {\n    one()\n    two()\n    three()\n}\n"
        ]
        let corpus = try texts.map { try FunctionIdentityPBT.corpusSource($0) }

        #expect(EndingGen.bodied(in: corpus) == [0, 3])
    }

    /// The fixtures hold no multi-line string literal and no CR, so P4.8's
    /// examples carry those classes.
    @Test("a hundred CRLF cases reach each class of P4.8 an exact number of times")
    func endingClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = EndingGen.cases(in: corpus)
        for _ in 0..<IdentityGenTests.draws {
            let ending = try generator.run(using: &random, limit: 1)
            let lines = try #require(FunctionIdentityPBT.historyLines(ending.lineFeed, path: ending.path))
            let source = corpus[ending.fileIndex]
            for label in FunctionIdentityPBT.endingLabels(of: ending, source: source, lines: lines) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a file with body lines": 59,
            "a hunk adding lines alone": 38,
            "a hunk removing several lines": 67,
            "a hunk removing the file's last line": 9,
            "several hunks of the file": 53
        ])
    }
}
