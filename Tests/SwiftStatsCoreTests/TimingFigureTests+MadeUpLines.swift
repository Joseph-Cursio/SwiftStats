//
//  TimingFigureTests+MadeUpLines.swift
//  SwiftStatsCoreTests
//
//  The line numbers `#sourceLocation(file:line:)` gives, which the compiler
//  prints with the file's real path: a time at one goes to the file (issue
//  146).
//

import Foundation
import SwiftParser
@testable import SwiftStatsCore
import Testing

extension TimingFigureTests {
    /// `lines` as a file.
    private static func parsed(_ lines: [String]) -> ParsedFile {
        let source = lines.joined(separator: "\n")
        return ParsedFile(
            path: file,
            source: source,
            tree: Parser.parse(source: source),
            hasByteOrderMark: false,
            sha256: ContentHash.sha256(Data(source.utf8))
        )
    }

    @Test("a time at a line number a #sourceLocation gives goes to the file, one at another line to the function there")
    func madeUpLine() throws {
        let source = """
            func first() -> Int { 1 }
            func second() -> Int { 2 }
            #sourceLocation(file: "Grammar.yy", line: 1)
            func parse() -> Int { 3 }
            #sourceLocation()
            func last() -> Int { 4 }

            """
        let library = try Library(TemporaryPackage([Self.file: source]))
        defer { library.package.remove() }
        let mapped = library.mapper.map([1, 2, 6].map { line in
            Self.entry(.function, 100, line: line, column: 6, root: library.root)
        })
        #expect(mapped.records.map(\.key) == ["Lib::func last() -> Int", "Lib::func second() -> Int"])
        #expect(mapped.attachments == [
            BuildAttachment(owner: Self.file, attachedTo: .file, milliseconds: 1, slowestExpression: nil)
        ])
    }

    @Test("a directive numbers the lines after it, up to the next directive or the file's end")
    func madeUpRanges() {
        #expect(MadeUpLines.ranges(in: Self.parsed(["let one = 1", "let two = 2"])).isEmpty)
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "#sourceLocation(file: \"A.yy\", line: 40)",
            "let one = 1",
            "let two = 2",
            "#sourceLocation(file: \"B.yy\", line: 1_000)",
            "let three = 3",
            "#sourceLocation()",
            "let four = 4"
        ])) == [40...41, 1_000...1_000])
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "let one = 1",
            "#sourceLocation(file: \"A.yy\", line: 7)",
            "let two = 2",
            "let three = 3"
        ])) == [7...8])
    }

    @Test("the empty line after a final newline gets no number, so the line past the range keeps its time")
    func finalNewline() {
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "func one() {}",
            "func two() {}",
            "func three() {}",
            "#sourceLocation(file: \"A.yy\", line: 1)",
            "func four() {}",
            "func five() {}",
            ""
        ])) == [1...2])
    }

    @Test("a directive that gives the next line its real number makes up none, though another's can be the same")
    func realNumbers() {
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "#sourceLocation(file: \"A.swift\", line: 2)",
            "let one = 1",
            "#sourceLocation(file: \"A.yy\", line: 6)",
            "let two = 2",
            "#sourceLocation(file: \"A.swift\", line: 6)",
            "let three = 3",
            "let four = 4"
        ])) == [6...6])
    }

    @Test("a directive with no line after it, and one only named in a comment, number none")
    func noMadeUpLines() {
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "#sourceLocation(file: \"A.yy\", line: 7)",
            "#sourceLocation()",
            "// #sourceLocation(file: \"A.yy\", line: 7)",
            "let one = 1"
        ])).isEmpty)
    }

    @Test("a line number at the top of an Int stops there")
    func highestLine() {
        #expect(MadeUpLines.ranges(in: Self.parsed([
            "#sourceLocation(file: \"A.yy\", line: \(Int.max))",
            "let one = 1",
            "let two = 2"
        ])) == [Int.max...Int.max])
    }
}
