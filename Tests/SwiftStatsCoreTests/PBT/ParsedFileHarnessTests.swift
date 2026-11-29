import Foundation
@testable import SwiftStatsCore
import Testing

/// The production decode path the identity properties take (design §2):
/// `ParsedFileHarness` decodes a file's bytes as a scan does, so a file
/// starting with a byte order mark decodes without it and its line-1
/// columns move by the mark's 3 bytes, CRLF and LF line ends give the same
/// records when no multi-line string literal spans a line end (such a
/// literal's CRLF body keeps today's body-hash rule and hashes differently,
/// decision U9, pinned in steps 18 and 21), bytes that aren't UTF-8 decode
/// to nothing where a scan skips the file with a warning, and a target's
/// files get the records a scan gives them.
@Suite("Parsed file harness")
struct ParsedFileHarnessTests {
    /// Two functions, the first on line 1, the second over three lines.
    static let twoFunctions = "func first() {}\nfunc second(_ value: Int) -> Int {\n    value + 1\n}\n"

    /// A file of several declarations with LF line ends and no multi-line
    /// string literal, whose CRLF form changes no token.
    static let severalDeclarations = """
        struct Shelf {
            var count = 0

            func stack(_ item: Int) -> Int {
                // Adds one.
                item + count
            }
        }

        extension Shelf {
            subscript(index: Int) -> Int { index }
        }

        """

    /// A UTF-8 file's bytes with `bad` in a comment on its second line.
    static func withBadBytes(_ bad: [UInt8]) -> Data {
        Data(Array("func kept() {}\n// ".utf8) + bad + Array("\n".utf8))
    }

    /// What identity compares of a record: key, range, body hash, body
    /// lines, parent and access.
    static func identity(_ record: FunctionRecord) -> String {
        let parent = record.parentKey ?? "-"
        let hash = "\(record.bodyHash) | \(record.bodyLines)"
        return "\(record.key) | \(record.range) | \(hash) | \(parent) | \(record.access)"
    }

    /// The records of `file`, walked alone in the context the harness gives it.
    static func records(of file: ParsedFile) -> [FunctionRecord] {
        ParsedFileHarness.contexts(of: [file]).flatMap { context in
            FunctionCollector.collect(file.tree, context: context)
        }
    }

    @Test("a file starting with a byte order mark decodes without it, its line-1 columns moved by 3 and nothing else")
    func byteOrderMark() throws {
        let plain = try #require(ParsedFileHarness.decoded(ParsedFileHarness.bytes(
            of: Self.twoFunctions,
            byteOrderMark: false
        )))
        let marked = try #require(ParsedFileHarness.decoded(ParsedFileHarness.bytes(
            of: Self.twoFunctions,
            byteOrderMark: true
        )))
        let plainRecords = Self.records(of: plain)
        let markedRecords = Self.records(of: marked)

        #expect(marked.hasByteOrderMark)
        #expect(plain.hasByteOrderMark == false)
        #expect(marked.source == Self.twoFunctions)
        #expect(marked.sha256 != plain.sha256)
        #expect(ParsedFileHarness.contexts(of: [marked]).map(\.firstLineColumnOffset) == [3])
        #expect(ParsedFileHarness.contexts(of: [plain]).map(\.firstLineColumnOffset) == [0])
        #expect(plainRecords.map(\.range) == [
            SourceSpan(start: SourcePosition(line: 1, column: 1), end: SourcePosition(line: 1, column: 15)),
            SourceSpan(start: SourcePosition(line: 2, column: 1), end: SourcePosition(line: 4, column: 1))
        ])
        #expect(markedRecords.map(\.range) == [
            SourceSpan(start: SourcePosition(line: 1, column: 4), end: SourcePosition(line: 1, column: 18)),
            SourceSpan(start: SourcePosition(line: 2, column: 1), end: SourcePosition(line: 4, column: 1))
        ])
        #expect(markedRecords.map(\.key) == plainRecords.map(\.key))
        #expect(markedRecords.map(\.bodyHash) == plainRecords.map(\.bodyHash))
    }

    @Test(
        """
        CRLF and LF line ends decode to the same records, ranges and body hashes when no multi-line \
        string literal spans a line end
        """,
        arguments: [false, true]
    )
    func lineEnds(byteOrderMark: Bool) throws {
        let crlf = Self.severalDeclarations.replacingOccurrences(of: "\n", with: "\r\n")
        let lineFeeds = try #require(ParsedFileHarness.decoded(ParsedFileHarness.bytes(
            of: Self.severalDeclarations,
            byteOrderMark: byteOrderMark
        )))
        let carriageReturns = try #require(ParsedFileHarness.decoded(ParsedFileHarness.bytes(
            of: crlf,
            byteOrderMark: byteOrderMark
        )))
        let expected = Self.records(of: lineFeeds).map(Self.identity)

        #expect(carriageReturns.source == crlf)
        #expect(carriageReturns.hasByteOrderMark == byteOrderMark)
        #expect(Self.records(of: lineFeeds).map(\.key) == [
            "Lib::Shelf::func stack(_: Int) -> Int",
            "Lib::Shelf::subscript(_: Int) -> Int"
        ])
        #expect(Self.records(of: carriageReturns).map(Self.identity) == expected)
    }

    @Test(
        "bytes that aren't UTF-8 decode to nothing, and a scan skips that file with a warning",
        arguments: [
            [0x80],
            [0xC3, 0x28],
            [0xED, 0xA0, 0x80],
            [0xFF],
            [0xF4, 0x90, 0x80, 0x80],
            [0xEF, 0xBB, 0xBF, 0xFE]
        ] as [[UInt8]]
    )
    func invalidBytes(bad: [UInt8]) throws {
        let data = Self.withBadBytes(bad)
        let package = try TemporaryPackage([
            "Sources/Lib/Bad.swift": "",
            "Sources/Lib/Good.swift": "func good() {}\n"
        ])
        defer { package.remove() }
        try data.write(to: package.root.appendingPathComponent("Sources/Lib/Bad.swift"))
        let targets = TargetResolver.resolve(try package.describer.describePackage(at: package.root))
        let measured = PackageScanner.measure(targets, root: package.root, configuration: SwiftStatsConfiguration())

        #expect(ParsedFileHarness.decoded(data, path: "Sources/Lib/Bad.swift") == nil)
        #expect(measured.warnings.contains(ScanWarning(
            file: "Sources/Lib/Bad.swift",
            message: "not readable as UTF-8; skipped"
        )))
        #expect(measured.records.map(\.key) == ["Lib::func good()"])
    }

    @Test("""
        the harness gives a target's files the records a scan gives them, with a byte order mark, CRLF line \
        ends and an extension whose type is declared in another file
        """)
    func agreesWithScan() throws {
        let files = [
            "Sources/Lib/Extensions.swift": [
                "extension Engine {", "    public func start() {}", "}",
                "public extension Shelf {", "    func stack() {}", "}", ""
            ].joined(separator: "\r\n"),
            "Sources/Lib/Plain.swift": "func helper() -> Int {\n    1\n}\n",
            "Sources/Lib/Types.swift": "\u{FEFF}public struct Shelf { func count() {} }\nstruct Engine {}\n"
        ]
        let package = try TemporaryPackage(files)
        defer { package.remove() }
        let targets = TargetResolver.resolve(try package.describer.describePackage(at: package.root))
        let measured = PackageScanner.measure(targets, root: package.root, configuration: SwiftStatsConfiguration())
        let decoded = try files.keys.sorted().map { path in
            try #require(ParsedFileHarness.decoded(
                try Data(contentsOf: package.root.appendingPathComponent(path)),
                path: path
            ))
        }
        let collected = zip(decoded, ParsedFileHarness.contexts(of: decoded)).flatMap { file, context in
            FunctionCollector.collect(file.tree, context: context)
        }
        let resolved = KeyCollisions.resolve(collected).records
        let access = Dictionary(uniqueKeysWithValues: resolved.map { ($0.key, $0.access) })

        #expect(decoded.map(\.hasByteOrderMark) == [false, false, true])
        #expect(resolved.map(Self.identity).sorted() == measured.records.map(Self.identity).sorted())
        #expect(resolved.count == 4)
        // The index over every file of the target caps `start` by `Engine`, declared in Types.swift.
        #expect(access["Lib::Engine::func start()"] == .internal)
    }
}
