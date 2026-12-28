//
//  MarkdownUnusedDeclarationsTests.swift
//  SwiftStatsCoreTests
//
//  The table of unused declarations in the report's Dead code section
//  (issue 183): each declaration once, though outskirts' two runs may both
//  list it, those that tests don't use first. The declarations are
//  hand-made.
//

@testable import SwiftStatsCore
import Testing

@Suite("Markdown unused declarations")
struct MarkdownUnusedDeclarationsTests {
    /// The table's header.
    private static let header = "| Kind | Name | Place | Used by tests | Via | Records covered |"

    /// An unused declaration `run` lists on `line`, its place in the run's
    /// output too.
    private static func declaration(
        _ run: DeadCodeRun,
        _ kind: String,
        _ name: String,
        line: Int
    ) -> DeadCodeDeclaration {
        DeadCodeDeclaration(
            run: run,
            ordinal: line,
            hint: DeadCodeMapper.unusedHint,
            hintText: nil,
            kind: kind,
            name: name,
            accessibility: "internal",
            attributes: [],
            modifiers: [],
            ids: [],
            modules: ["Lib"],
            entryClass: .production,
            file: "Sources/Lib/Lib.swift",
            line: line,
            column: 6,
            place: .file,
            owner: nil,
            module: "Lib",
            strippedLines: nil
        )
    }

    /// The section's lines from the one that counts `declarations`, when
    /// outskirts listed just those, to the end of their table.
    private static func table(_ declarations: [DeadCodeDeclaration]) throws -> [String] {
        let package = try TemporaryPackage(["Sources/Lib/Lib.swift": "struct Helper {}\n"])
        defer { package.remove() }
        var scan = try SnapshotHarness.scan(package, commit: "c1").report
        scan.deadCode = DeadCodeReport(
            version: PeripheryAdapter.checkedVersion,
            runs: [],
            declarations: declarations,
            records: [],
            dropped: [:],
            deadLines: [:]
        )
        let lines = MarkdownDeadCode.render(scan, runs: [])
        let hints = try #require(lines.firstIndex(of: "No other hints."))
        return Array(lines[(hints + 2)...].prefix { $0.hasPrefix("### ") == false }.dropLast())
    }

    @Test("a member that only the run with tests as roots lists reads no, and its type, which tests use, yes")
    func memberOfUsedType() throws {
        let lines = try Self.table([
            Self.declaration(.roots, "function.method.instance", "spare()", line: 2),
            Self.declaration(.production, "struct", "Helper", line: 1)
        ])

        #expect(lines == [
            "Unused production declarations: 2 (1 that tests don't use either, 1 that only tests use, directly or "
                + "through other code).",
            "",
            Self.header,
            "| --- | --- | --- | --- | --- | --- |",
            "| function.method.instance | `spare()` | Sources/Lib/Lib.swift:2 | no | — | 0 |",
            "| struct | `Helper` | Sources/Lib/Lib.swift:1 | yes | — | 0 |"
        ])
    }

    @Test("of 51 declarations both runs list, 50 have a row and none counts as used by tests")
    func cut() throws {
        let count = MarkdownList.limit + 1
        let lines = try Self.table(DeadCodeRun.ordered.flatMap { run in
            (1...count).map { Self.declaration(run, "function.free", "f\($0)()", line: $0) }
        })

        #expect(lines.first == "Unused production declarations: 51 (51 that tests don't use either, 0 that only tests "
            + "use, directly or through other code).")
        #expect(lines.filter { $0.hasPrefix("| function.free |") }.count == MarkdownList.limit)
        #expect(lines.contains { $0.contains("| yes |") } == false)
        #expect(lines.last == "(first 50 of 51; the JSON lists all)")
    }

    @Test("with no unused declaration the section says so, without a count")
    func none() throws {
        let lines = try Self.table([])

        #expect(lines == ["No unused production declarations."])
    }
}
