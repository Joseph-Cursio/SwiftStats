//
//  HistoryLineEndingTests.swift
//  SwiftStatsCoreTests
//
//  History of files whose lines end in CR LF (PRD §7.13, design B6,
//  decision U9): a CRLF file's body lines hash as its LF copy's, so a
//  function renamed with a small edit in a CRLF file is still matched by
//  a similar body; and a lone CR ends a line as the parser's line numbers
//  do, so it moves no body onto its neighbours' lines.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// History of files whose lines end in CR LF.
@Suite("History of CRLF files")
struct HistoryLineEndingTests {
    /// A function `name` of six body lines whose return adds `last`, its
    /// lines ending in CR LF when `crlf` is set.
    private static func sum(_ name: String, last: String, crlf: Bool) -> String {
        let source = """
            func \(name)() -> Int {
                let first = 1
                let second = 2
                let third = 3
                let fourth = 4
                let fifth = 5
                let sixth = 6
                return first + second + third + fifth + sixth + \(last)
            }

            """
        return crlf ? source.replacingOccurrences(of: "\n", with: "\r\n") : source
    }

    @Test("a CRLF file's body lines hash as its LF copy's, line for line (design B6)")
    func crlfBodyLines() {
        let plain = HistoryParser.parse(
            Self.sum("total", last: "fourth", crlf: false),
            path: "Sources/Lib/Sum.swift",
            module: "Lib",
            isTest: false
        )
        let converted = HistoryParser.parse(
            Self.sum("total", last: "fourth", crlf: true),
            path: "Sources/Lib/Sum.swift",
            module: "Lib",
            isTest: false
        )

        #expect(plain.lines["Lib::func total() -> Int"]?.count == 7)
        #expect(converted.lines == plain.lines)
    }

    @Test("a lone CR ends a line as the parser's line numbers do, so every body's line hashes stay its own")
    func loneCarriageReturns() {
        let file = Self.sum("total", last: "fourth", crlf: false) + Self.sum("again", last: "third", crlf: false)
        let parse = { (source: String) in
            HistoryParser.parse(source, path: "Sources/Lib/Sum.swift", module: "Lib", isTest: false).lines
        }
        let plain = parse("// note\n" + file)
        let insideBodies = file.replacingOccurrences(of: "    let first = 1\n", with: "    let first = 1\r")

        #expect(plain.count == 2)
        #expect(parse("// note\r" + file) == plain)
        #expect(parse("// note\n" + insideBodies) == plain)
        #expect(parse(file.replacingOccurrences(of: "\n", with: "\r")) == parse(file))
    }

    @Test("a function renamed with a small edit in a CRLF file is matched by a similar body (design B6)")
    func crlfSimilarBody() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        // Kept as written, whatever the user's own settings: core.autocrlf
        // off, and a `-text` attribute in .git/info/attributes, which
        // outranks a `text` attribute from a global attributes file.
        try repository.git(["config", "core.autocrlf", "false"])
        try repository.write([".git/info/attributes": "* -text\n"])
        try repository.write(["Sources/Lib/Sum.swift": Self.sum("total", last: "fourth", crlf: true)])
        try repository.commit("Add the sum", day: 0)
        try repository.write(["Sources/Lib/Sum.swift": Self.sum("sum", last: "fourth * 2", crlf: true)])
        try repository.commit("Rename the sum", day: 3)

        let blob = try repository.git(["cat-file", "-p", "HEAD:Sources/Lib/Sum.swift"])
        let sum = try #require(try repository.history().family("func sum()"))

        #expect(blob.contains("\r\n"))
        #expect(sum.allChanges == 2)
        #expect(sum.tracedBy == .similarBody)
    }
}
