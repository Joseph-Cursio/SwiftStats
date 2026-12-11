//
//  TypeDiffTests+Markdown.swift
//  SwiftStatsCoreTests
//
//  The diff's Markdown "Types" table (M7b, design §8.2): after the
//  functions, each type by M7's name form, its file when file-scoped,
//  "(extension group)" or its local-to key, its change, its deltas with
//  arrows and its facts; at most 50 rows, then a line saying the JSON
//  lists all. No table when no type changed.
//

@testable import SwiftStatsCore
import Testing

extension TypeDiffTests {
    @Test("the Markdown lists each changed type by name, with its change, deltas with arrows and facts")
    func markdownTable() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        var changed = SyntaxTypeSamples.Values()
        (changed.nom, changed.kind) = (8, .classType)
        let group = SyntaxTypeSamples.group("Core", "Swift.String")
        let local = SyntaxTypeSamples.identity("Core", "Probe", localTo: "Core::run()")
        let scoped = SyntaxTypeSamples.identity("Core", "Hidden", typeFile: "Sources/Core/Hidden.swift")

        let diff = try Self.diff(
            [SyntaxTypeSamples.type("Core", "Box"), SyntaxTypeSamples.type(scoped)],
            [
                SyntaxTypeSamples.type("Core", "Box", changed), SyntaxTypeSamples.type(group),
                SyntaxTypeSamples.type(local)
            ],
            in: made
        )
        let markdown = MarkdownDiff.render(diff)

        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let start = try #require(lines.firstIndex(of: "## Types"))
        #expect(Array(lines[(start + 2)...(start + 7)]) == [
            "| Type | Change | Metrics | Facts |",
            "| --- | --- | --- | --- |",
            "| `Core::Box` | changed | nom 6 → 8 | kind: struct → class |",
            "| `Core::Hidden` (Sources/Core/Hidden.swift) | removed |  |  |",
            "| `Core::Probe` (local to `Core::run()`) | added |  |  |",
            "| `Core::Swift.String` (extension group) | added |  |  |"
        ])
        #expect(start > (lines.firstIndex(of: "## Functions") ?? Int.max))
        #expect(MarkdownDiff.render(try Self.diff([], [], in: made)).contains("## Types") == false)
    }

    @Test("the Types table stops at 50 rows and says the JSON lists all")
    func markdownCap() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let added = (1...51).map { SyntaxTypeSamples.type("Core", "Type\(1_000 + $0)") }

        let diff = try Self.diff([], added, in: made)
        let markdown = MarkdownDiff.render(diff)

        #expect(diff.types.count == 51)
        #expect(markdown.contains("| `Core::Type1050` | added |  |  |"))
        #expect(markdown.contains("Type1051") == false)
        #expect(markdown.contains("(first 50 of 51; the JSON lists all)"))
    }
}
