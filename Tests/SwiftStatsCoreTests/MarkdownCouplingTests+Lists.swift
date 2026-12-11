//
//  MarkdownCouplingTests+Lists.swift
//  SwiftStatsCoreTests
//
//  The coupling Markdown's other states and its lists (M7b, design §8.5,
//  O10), on the Coupling fixture's T0 scan with hand-made coupling: the
//  first line naming a missing platform table; a report from before M7b
//  saying so in both places; the type lists covering production nominal
//  types only, highest first and then in identity order, the cycles of
//  test targets left out, the import pairs some unconditional import makes
//  left out of the conditional lines, and the totals over production
//  types; the empty lists' sentences; every list cut at 50 rows (the two
//  top lists at 10), saying how many there are; three examples per kind,
//  a long cycle by its first three members; a type name holding a
//  backtick staying one code span. The hand-made blocks are in
//  `MarkdownCouplingTests+Samples`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The coupling Markdown's states, populations, orders and caps.
extension MarkdownCouplingTests {
    /// `report` with `platformTable` in its metrics, through its JSON.
    private static func report(_ report: ScanReport, platformTable: String) throws -> ScanReport {
        let encoded = try ScanReportEncoder.encode(report)
        var object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var metrics = try #require(object["metrics"] as? [String: Any])
        metrics["platformTable"] = platformTable
        object["metrics"] = metrics
        let edited = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(ScanReport.self, from: edited)
    }

    /// `scan` with `syntax` as its coupling block.
    static func scan(_ scan: ScanReport, _ syntax: SyntaxCouplingReport) -> ScanReport {
        var edited = scan
        edited.syntaxCoupling = syntax
        return edited
    }

    /// The table rows of `lines` from the line `start` up to the first
    /// that begins with `end`, header and separator included.
    static func rows(_ lines: [String], from start: String, until end: String) -> [String] {
        IndexReportHarness.part(lines, from: start, to: end).filter { $0.hasPrefix("| ") }
    }

    /// The type rows of `lines` from the line `start` up to the first that
    /// begins with `end`.
    static func typeRows(_ lines: [String], from start: String, until end: String) -> [String] {
        rows(lines, from: start, until: end).filter { $0.hasPrefix("| `") }
    }

    @Test("the first line names a missing platform table and says what that means; a found one adds nothing")
    func missingTable() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let missing = try Self.report(outcome.report, platformTable: PlatformTableLocator.missing.sdkVersion)
            let found = try Self.report(outcome.report, platformTable: "27.2")

            let sentence: String = "SwiftCodeMetrics: coupling coupling-2, platform table missing, swift-syntax "
                + "603.0.2. The platform table wasn't found beside swiftstats, so platform types counted as external, "
                + "and this scan's coupling doesn't compare with a scan that found it."
            #expect(MarkdownCoupling.render(missing).first == sentence)
            #expect(MarkdownCoupling.render(found).first
                == "SwiftCodeMetrics: coupling coupling-2, platform table 27.2, swift-syntax 603.0.2.")
        }
    }

    @Test("a report from before M7b says so in the Coupling (T0) section and in the Syntax and index subsection")
    func predatesM7b() async throws {
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            var older = outcome.report
            older.syntaxCoupling = nil

            #expect(MarkdownCoupling.render(older) == ["Not collected: the snapshot predates M7b."])
            #expect(MarkdownIndex.crossCheck(older) == ["Not compared: the snapshot predates M7b."])
            #expect(Array(MarkdownIndex.render(older).suffix(3))
                == [Self.subsection, "", "Not compared: the snapshot predates M7b."])
        }
    }

    @Test("""
        the type lists hold production nominal types, highest first then in identity order; test cycles, \
        partly conditional pairs and test targets' unresolved extensions are left out
        """)
    func populations() async throws {
        var test = Self.values(ce: 9, wmc: 9, lcom4: 9)
        test.isTest = true
        test.cycle = 2
        var ping = Self.values(ce: 3, wmc: 4, lcom4: 3)
        ping.cycle = 1
        var pong = Self.values(ce: 3, wmc: 4, lcom4: 2)
        pong.cycle = 1
        pong.unresolved = ["Missing", "Other"]
        var lone = Self.values(ce: 5, wmc: 0, lcom4: nil)
        lone.unresolved = ["Missing"]
        let pairs = [
            Self.pair("CouplingCore", "Glibc", facts: 2, conditional: 2),
            Self.pair("CouplingCore", "Musl", facts: 2, conditional: 1)
        ]
        let population = Population(
            lone: lone,
            ping: ping,
            pong: pong,
            test: test,
            group: Self.values(ce: 9, wmc: 9, lcom4: 9),
            pairs: pairs
        )
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let lines = MarkdownCoupling.render(Self.scan(outcome.report, Self.populations(population)))

            #expect(lines.contains("- conditional: `CouplingCore → Glibc` (`os(Linux)`)"))
            #expect(lines.contains { $0.contains("Musl") } == false)
            #expect(IndexReportHarness.part(lines, from: "Type cycles (syntax):", to: "Most coupled") == [
                "Type cycles (syntax):", "", "| Cycle | Size | Types |", "| --- | --- | --- |",
                "| 1 | 2 | `CouplingCore::Ping`, `CouplingCore::Pong` |", "",
                "(cycles left out, not wholly of production types: 1 of 2; the JSON lists all)", ""
            ])
            #expect(Self.typeRows(lines, from: "Most coupled types:", until: "Heaviest") == [
                "| `CouplingCore::Lone` | 5 | 5 / 0 / 0 / 0 | 5 |",
                "| `CouplingCore::Ping` | 3 | 3 / 0 / 0 / 0 | 5 |",
                "| `CouplingCore::Pong` | 3 | 3 / 0 / 0 / 0 | 5 |"
            ])
            #expect(Self.typeRows(lines, from: "Heaviest types:", until: "Types with") == [
                "| `CouplingCore::Ping` | 4 | 7 | 6 |", "| `CouplingCore::Pong` | 4 | 7 | 6 |"
            ])
            #expect(Self.typeRows(lines, from: "Types with LCOM4 > 1:", until: "Totals") == [
                "| `CouplingCore::Ping` | 3 | 6 | 2 |", "| `CouplingCore::Pong` | 2 | 6 | 2 |"
            ])
            #expect(lines.contains("LCOM4 not defined: 0 not_applicable_kind, 0 no_stored_properties, 0 "
                + "fewer_than_two_members, 1 no_state_use."))
            #expect(lines.last == "Totals over production types: type edges 2, unresolved type names (distinct) 2, "
                + "ambiguous names (distinct) 0, unresolved extensions 1.")
        }
    }

    @Test("empty lists read their sentences, and a cross-check with no item says none is unclassified")
    func emptyLists() async throws {
        let lone = Self.type("Lone", Self.values(ce: 0, wmc: 0, lcom4: 1))
        let syntax = SyntaxTypeSamples.report([lone], edges: [], unresolved: [])
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let scan = Self.scan(outcome.report, syntax.with(crossCheck: Self.compared([])))
            let lines = MarkdownCoupling.render(scan)
            let crossCheck = MarkdownIndex.crossCheck(scan)

            for sentence in [
                "No type cycles in the syntax graph.", "No production type names another type of its module.",
                "No production type has a member with cognitive complexity.",
                "Every type with state is cohesive (LCOM4 ≤ 1)."
            ] {
                #expect(lines.contains(sentence), "\(sentence)")
            }
            #expect(lines.contains { $0.hasPrefix("- conditional:") } == false)
            #expect(crossCheck.first == "Agreements: modulePairs 1, moduleValues 1, edges 1, referrers 1, cycles 1.")
            #expect(crossCheck.contains("No difference between the two sides."))
            #expect(crossCheck.contains("No classified difference."))
            #expect(crossCheck.contains(MarkdownIndex.noneUnclassified))
            let last = try #require(crossCheck.last)
            #expect(last.hasPrefix("Values with no index counterpart: fanOut, fanOutImplicitMember,"))
        }
    }

    @Test("""
        lists stop at 50 rows and the top lists at 10, saying how many there are; a name with a backtick stays \
        one code span
        """)
    func capped() async throws {
        let many = Self.many(Self.values(ce: 2, wmc: 2, lcom4: 2))
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let lines = MarkdownCoupling.render(Self.scan(outcome.report, many))

            #expect(lines.count { $0.hasPrefix("- conditional:") } == 50)
            #expect(lines.count { $0 == "(first 50 of 55; the JSON lists all)" } == 3)
            #expect(lines.count { $0 == "(first 10 of 55; the JSON lists all)" } == 2)
            #expect(Self.rows(lines, from: "Type cycles (syntax):", until: "Most coupled").count == 2 + 50)
            #expect(Self.rows(lines, from: "Most coupled types:", until: "Heaviest").count == 2 + 10)
            #expect(Self.rows(lines, from: "Heaviest types:", until: "Types with").count == 2 + 10)
            #expect(Self.rows(lines, from: "Types with LCOM4 > 1:", until: "LCOM4 not").count == 2 + 50)
            #expect(lines.contains("| ``CouplingCore::Type`1`` | 2 | 2 / 0 / 0 / 0 | 5 |"))
        }
    }

    @Test("""
        each kind shows its first three examples, a long cycle its first three members; the unclassified items \
        stop at 50, saying how many there are
        """)
    func examplesAndUnclassified() async throws {
        let many = Self.many(Self.values(ce: 2, wmc: 2, lcom4: 2))
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let crossCheck = MarkdownIndex.crossCheck(Self.scan(outcome.report, many))
            let examples = IndexReportHarness.part(crossCheck, from: "Examples:", to: "Unclassified")
            let unclassified = IndexReportHarness.part(crossCheck, from: "Unclassified:", to: "Values with")

            #expect(examples.filter { $0.hasPrefix("| crossModule |") } == [
                "| crossModule | modulePairs | index | `A → B1` |",
                "| crossModule | modulePairs | index | `A → B2` |",
                "| crossModule | modulePairs | index | `A → B3` |"
            ])
            #expect(examples.contains("| nestingFamily | cycles | index | `CouplingCore::P`, `CouplingCore::Q`, "
                + "`CouplingCore::R` and 2 more |"))
            #expect(examples.contains { $0.hasPrefix("| unclassified |") } == false)
            #expect(unclassified.count { $0.hasPrefix("| testModules | syntax | `T") } == 50)
            #expect(unclassified.contains("| testModules | syntax | `T50`: 50 syntax edges |"))
            #expect(unclassified.contains("(first 50 of 55; the JSON lists all)"))
            #expect(crossCheck.contains("| crossModule | index | B | across modules; SwiftCodeMetrics' `ce` is "
                + "module-local | modulePairs | 5 |"))
        }
    }
}
