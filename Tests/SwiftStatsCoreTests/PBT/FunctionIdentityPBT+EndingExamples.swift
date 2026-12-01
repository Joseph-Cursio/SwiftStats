//
//  FunctionIdentityPBT+EndingExamples.swift
//  SwiftStatsCoreTests
//
//  P4.8's examples (a function's body lines and two hunks, a file cut
//  after a function's last line, with no line break after it, and a
//  multi-line string literal, whose body lines stay though its body hash
//  changes), and a meta-test that feeds planted defects' body lines and
//  hunks to its check: a split on `Character("\n")` in either reader, a
//  CR hashed with its line, and a lone CR that ends no line. The
//  property, its check and its classes are in
//  `FunctionIdentityPBT+Endings`.
//

import Foundation
import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// P4.8's examples and meta-test.
extension FunctionIdentityPBT {
    /// `bytes` as UTF-8 text; empty when they aren't UTF-8.
    static func text(of bytes: [UInt8]) -> String {
        String(bytes: bytes, encoding: .utf8) ?? ""
    }

    /// The body lines `HistoryParser.parse` gives `source`, a file at the
    /// default path that isn't test code, its lines split by `split`
    /// instead of its own split, as a planted defect splits them.
    static func historyLines(_ source: String, split: (String) -> [Substring]) -> BodyLines {
        let path = ParsedFileHarness.defaultPath
        let tree = Parser.parse(source: source)
        let context = FileContext(
            module: ParsedFileHarness.module,
            file: path,
            isTestTarget: false,
            testCaseClasses: [],
            converter: SourceLocationConverter(fileName: path, tree: tree),
            firstLineColumnOffset: 0
        )
        let records = KeyCollisions.resolve(FunctionCollector.collect(tree, context: context)).records
        return HistoryParser.bodyLines(of: records, sourceLines: split(source))
    }

    @Test("a file's CR LF and CR copies keep its function's body lines, and a diff of it reads as its two hunks")
    func crlfKeepsLinesAndHunks() throws {
        let runs = [EndingRun(gap: 1, removed: 1, added: 1), EndingRun(gap: 2, removed: 2, added: 0)]
        let ending = try Self.endingCase(Self.endingSource, cut: nil, runs: runs)
        let file = Self.endingFile(at: ending.path)
        let stored = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.lineFeed)])
        let crlf = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.crlf)])
        let lone = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.carriageReturns)])
        let plain = try #require(Self.historyFile(of: file, in: stored))
        let copies = (crlf: Self.bodyLines(of: file, in: crlf), carriageReturns: Self.bodyLines(of: file, in: lone))
        let hunks = (
            lineFeed: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.lineFeed).data),
                packagePath: EndingCase.package
            ),
            crlf: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.carriageReturnLineFeed).data),
                packagePath: EndingCase.package
            )
        )

        #expect(Self.checkEndings(ending, stored: plain, converted: copies, hunks: hunks))
        #expect(plain.lines.mapValues(\.count) == ["Lib::func total() -> Int": 3])
        #expect(hunks.crlf == [
            "F1.swift": [DiffHunk(start: 2, count: 1), DiffHunk(start: 6, count: 2)],
            "F2.swift": [DiffHunk(start: 1, count: 1)]
        ])
    }

    @Test("a file cut after a function's last line keeps its body lines in CR LF and CR, and a diff notes the cut")
    func cutKeepsLinesAndHunks() throws {
        let runs = [EndingRun(gap: 1, removed: 1, added: 1), EndingRun(gap: 0, removed: 2, added: 0)]
        let ending = try Self.endingCase(Self.endingSource, cut: 4, runs: runs)
        let file = Self.endingFile(at: ending.path)
        let stored = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.lineFeed)])
        let crlf = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.crlf)])
        let lone = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.carriageReturns)])
        let plain = try #require(Self.historyFile(of: file, in: stored))
        let copies = (crlf: Self.bodyLines(of: file, in: crlf), carriageReturns: Self.bodyLines(of: file, in: lone))
        let hunks = (
            lineFeed: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.lineFeed).data),
                packagePath: EndingCase.package
            ),
            crlf: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.carriageReturnLineFeed).data),
                packagePath: EndingCase.package
            )
        )

        #expect(Self.checkEndings(ending, stored: plain, converted: copies, hunks: hunks))
        #expect(ending.lineFeed.last == UInt8(ascii: "}"))
        #expect(Self.endingLabels(of: ending, stored: plain).contains(Self.bodyOnLastLine))
        #expect(plain.lines.mapValues(\.count) == ["Lib::func total() -> Int": 3])
        #expect(ending.diff(.carriageReturnLineFeed).lines.contains { $0.bytes == Array(DiffDraft.noNewline.utf8) })
        #expect(hunks.crlf == [
            "F1.swift": [DiffHunk(start: 2, count: 1), DiffHunk(start: 4, count: 2)],
            "F2.swift": [DiffHunk(start: 1, count: 1)]
        ])
    }

    @Test("U9: a multi-line string literal in CR LF or CR keeps its body lines, though its body hash changes")
    func crlfLiteralKeepsLines() throws {
        let ending = try Self.endingCase(Self.banner, cut: nil, runs: [EndingRun(gap: 2, removed: 1, added: 1)])
        let file = Self.endingFile(at: ending.path)
        let stored = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.lineFeed)])
        let crlf = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.crlf)])
        let lone = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.carriageReturns)])
        let plain = try #require(Self.historyFile(of: file, in: stored))
        let copies = (crlf: Self.bodyLines(of: file, in: crlf), carriageReturns: Self.bodyLines(of: file, in: lone))
        let hunks = (
            lineFeed: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.lineFeed).data),
                packagePath: EndingCase.package
            ),
            crlf: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.carriageReturnLineFeed).data),
                packagePath: EndingCase.package
            )
        )
        let parse = { (bytes: [UInt8]) in
            HistoryParser.parse(
                Self.text(of: bytes),
                path: ending.path,
                module: ParsedFileHarness.module,
                isTest: false
            )
        }

        #expect(Self.checkEndings(ending, stored: plain, converted: copies, hunks: hunks))
        #expect(plain.lines.mapValues(\.count) == ["Lib::func banner() -> String": 3])
        #expect(parse(ending.crlf).rows.map(\.bodyHash) != parse(ending.lineFeed).rows.map(\.bodyHash))
    }

    @Test("a planted defect's body lines or hunks fail P4.8's law")
    func endingDefectsDetected() throws {
        let runs = [EndingRun(gap: 1, removed: 1, added: 1), EndingRun(gap: 2, removed: 2, added: 0)]
        let ending = try Self.endingCase(Self.endingSource, cut: nil, runs: runs)
        let crlfText = Self.text(of: ending.crlf)
        let loneText = Self.text(of: ending.carriageReturns)
        let scalarSplit = { (text: String, separator: Unicode.Scalar) in
            text.unicodeScalars.split(separator: separator, omittingEmptySubsequences: false).map { Substring($0) }
        }
        let file = Self.endingFile(at: ending.path)
        let stored = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.lineFeed)])
        let crlf = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.crlf)])
        let lone = HistoryParser.parseAll([file], contents: [Self.endingBlob: Data(ending.carriageReturns)])
        let plain = try #require(Self.historyFile(of: file, in: stored))
        let converted = try #require(Self.bodyLines(of: file, in: crlf))
        let loneLines = try #require(Self.bodyLines(of: file, in: lone))
        let crlfDiff = GitChanges.text(of: ending.diff(.carriageReturnLineFeed).data)
        let hunks = (
            lineFeed: GitChanges.hunks(
                inDiff: GitChanges.text(of: ending.diff(.lineFeed).data),
                packagePath: EndingCase.package
            ),
            crlf: GitChanges.hunks(inDiff: crlfDiff, packagePath: EndingCase.package)
        )
        let check = { (crlfLines: BodyLines, carriageReturns: BodyLines, crlfHunks: [String: [DiffHunk]]) in
            Self.checkEndings(
                ending,
                stored: plain,
                converted: (crlfLines, carriageReturns),
                hunks: (hunks.lineFeed, crlfHunks)
            )
        }

        #expect(Self.historyLines(crlfText) { scalarSplit($0, "\n") } == converted)
        #expect(Self.historyLines(loneText) { scalarSplit($0, "\r") } == loneLines)
        #expect(check(converted, loneLines, hunks.crlf))
        PlantedDefect.expectDetected("body lines split on Characters (B6 undone)", sourceLocation: #_sourceLocation) {
            let joined = Self.historyLines(crlfText) { $0.split(separator: "\n", omittingEmptySubsequences: false) }
            return check(joined, loneLines, hunks.crlf)
        }
        PlantedDefect.expectDetected("a CR hashed with its line", sourceLocation: #_sourceLocation) {
            let marked = Self.historyLines(crlfText) { text in
                scalarSplit(text, "\n").map { Substring($0.replacingOccurrences(of: "\r", with: "~")) }
            }
            return check(marked, loneLines, hunks.crlf)
        }
        PlantedDefect.expectDetected("a lone CR that ends no line", sourceLocation: #_sourceLocation) {
            check(converted, Self.historyLines(loneText) { scalarSplit($0, "\n") }, hunks.crlf)
        }
        PlantedDefect.expectDetected("diff lines split on Characters (B5 undone)", sourceLocation: #_sourceLocation) {
            let text = GitOutputPBT.joinedAfterCarriageReturns(crlfDiff)
            return check(converted, loneLines, GitChanges.hunks(inDiff: text, packagePath: EndingCase.package))
        }
    }
}
