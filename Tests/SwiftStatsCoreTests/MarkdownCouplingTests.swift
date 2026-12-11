//
//  MarkdownCouplingTests.swift
//  SwiftStatsCoreTests
//
//  The report's coupling Markdown (M7b, design §8.5, §9.2 step 8b): on the
//  Coupling fixture's T1 snapshot, scanned with the committed fixture
//  platform table (design §1.4) and stored and reported as `report` does,
//  the `## Coupling (T0)` section and the Build and index section's last
//  part, `### Syntax and index`, are the golden text
//  `Tests/Fixtures/Coupling.golden.md`; the section sits after "Findings
//  by kind" and before "Side effects", and reads the same at T0. A T0
//  report's Build and index section is "Not collected: …" followed by the
//  subsection with the `needsIndex` text (O5). The missing-table line,
//  the reports from before M7b, the populations, orders and caps of the
//  lists are in `MarkdownCouplingTests+Lists`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The coupling Markdown (M7b design §8.5).
@Suite("Markdown coupling")
struct MarkdownCouplingTests {
    /// The golden text of the two parts on the fixture.
    private static let golden = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
        .appendingPathComponent("Coupling.golden.md")
    /// The subsection's heading.
    static let subsection = "### Syntax and index"
    /// The T0 Build and index section: "Not collected", then the
    /// subsection with the `needsIndex` text.
    private static let notCollected = [
        "Not collected: skipped, not requested; scan --index runs it.",
        "",
        subsection,
        "",
        "needs index: skipped, not requested; scan --index runs it"
    ]

    /// The Markdown of `outcome`'s snapshot, stored and reported as
    /// `report` does.
    static func markdown(_ outcome: IndexGroupHarness.Outcome) throws -> String {
        try IndexReportHarness.markdown(outcome.snapshot)
    }

    /// The two parts of `markdown` the golden text holds: the Coupling
    /// (T0) section with its heading, and the cross-check subsection to
    /// the end of its section.
    static func parts(_ markdown: String) -> String {
        let coupling = IndexReportHarness.section("Coupling (T0)", of: markdown)
        let index = IndexReportHarness.section("Build and index", of: markdown)
        let crossCheck = IndexReportHarness.part(index, from: subsection, to: "## ")
        return (["## Coupling (T0)", ""] + coupling + [""] + crossCheck).joined(separator: "\n") + "\n"
    }

    /// To accept a deliberate change, run with `SWIFTSTATS_UPDATE_GOLDEN=1`
    /// and review the diff of `Tests/Fixtures/Coupling.golden.md`.
    @Test("""
        the fixture's Coupling (T0) section and Syntax and index subsection are the golden text, the subsection \
        last in its section and the section between Findings by kind and Side effects
        """)
    func fixture() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let markdown = try Self.markdown(outcome)
            let actual = Self.parts(markdown)
            if ProcessInfo.processInfo.environment["SWIFTSTATS_UPDATE_GOLDEN"] == "1" {
                try actual.write(to: Self.golden, atomically: true, encoding: .utf8)
            }
            let expected = try String(contentsOf: Self.golden, encoding: .utf8)
            #expect(
                actual == expected,
                "coupling Markdown differs from Coupling.golden.md; to accept, set SWIFTSTATS_UPDATE_GOLDEN=1"
            )

            let index = IndexReportHarness.section("Build and index", of: markdown)
            let tail = IndexReportHarness.part(index, from: Self.subsection, to: "## ")
            #expect(tail.isEmpty == false)
            #expect(Array(index.suffix(tail.count)) == tail)
            #expect(index.first == "Status: build ran; index ran.")
            let headings = markdown.components(separatedBy: "\n")
                .filter { $0.hasPrefix("## ") || $0.hasPrefix("### F") }
            let place = try #require(headings.firstIndex(of: "## Coupling (T0)"))
            #expect(headings[place - 1] == "### Findings by kind")
            #expect(headings[place + 1] == "## Side effects")
            #expect(try Self.markdown(outcome) == markdown)
        }
    }

    @Test("""
        a T0 report's Build and index section is "Not collected" and then the subsection's needs-index text; its \
        Coupling (T0) section is the T1 report's
        """)
    func syntaxOnly() async throws {
        var indexed: [String] = []
        try await CouplingFixtureScan.indexed().run { _, outcome in
            indexed = IndexReportHarness.section("Coupling (T0)", of: try Self.markdown(outcome))
        }
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let markdown = try Self.markdown(outcome)

            #expect(IndexReportHarness.section("Build and index", of: markdown) == Self.notCollected)
            #expect(MarkdownIndex.render(outcome.report) == Self.notCollected)
            #expect(indexed.count > 20)
            #expect(IndexReportHarness.section("Coupling (T0)", of: markdown) == indexed)
        }
    }
}
