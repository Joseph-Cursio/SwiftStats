//
//  MarkdownOrderTests.swift
//  SwiftStatsCoreTests
//
//  The orders only the Markdown report has compare texts in NFC by their
//  bytes (decided 2026-12-08): modules by name in every section that
//  lists them, findings of one count by tool and rule or kind, operators,
//  other tiers and the slowest functions and expressions of one time by
//  key, here; the Build and index and Dead code sections' own orders in
//  `MarkdownOrderTests+Index`. Each example lists both pairs of
//  `NFCPairs` both ways round and compares UTF-8 bytes. A respelled
//  prefix shows an order that followed the listing; the Hangul pair shows
//  `String <`'s wrong way round. Where the section groups by a dictionary
//  or set first, its own order replaces the listing, and the Hangul pair
//  is the one `String <` gets wrong whatever that order is.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The Markdown report's own orders, in NFC.
@Suite("Markdown orders in NFC")
struct MarkdownOrderTests {
    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// The bytes of `listing`'s texts in NFC-byte order, `times` over.
    static func repeated(_ listing: M4OrderTests.Listing, _ times: Int) -> [[UInt8]] {
        Array(repeatElement(bytes([listing.first, listing.second]), count: times).joined())
    }

    /// The bytes of the cell in `column` of each table row of `lines` whose
    /// cell there is one of `texts`, byte for byte, in row order.
    static func cells(_ lines: [String], column: Int, among texts: [String]) -> [[UInt8]] {
        let wanted = Set(bytes(texts))
        let rows = lines.filter { $0.hasPrefix("| ") }.map { $0.dropFirst(2).components(separatedBy: " | ") }
        return rows.filter { $0.count > column }.map { Array($0[column].utf8) }.filter(wanted.contains)
    }

    /// `scan` with its module roll-up `module` replaced by `rollup` renamed
    /// to each of `names`, in that order.
    static func modules(_ scan: ScanReport, replacing rollup: Rollup, by names: [String]) throws -> ScanReport {
        var renamed = scan
        let copies = try names.map { name in
            try MarkdownMutationTests.edited(rollup) { $0["name"] = name }
        }
        renamed.rollups = scan.rollups.filter { $0.scope != .module || $0.name != rollup.name } + copies
        return renamed
    }

    /// `scanned`'s report, its signals left out.
    private static func report(_ scanned: ScannedSnapshot, scan: ScanReport) -> SnapshotReport {
        SnapshotReport(snapshot: scanned.info, signals: [], thresholds: SignalThresholds(), scan: scan)
    }

    /// An algebraic candidate of tier `tier`, in no file.
    private static func candidate(_ tier: String, identity: String) -> PropertyCandidate {
        PropertyCandidate(
            identity: identity,
            population: .algebraic,
            template: "idempotence",
            tier: tier,
            score: 0,
            blocked: false,
            function: "f()",
            typeName: nil,
            location: nil,
            site: nil,
            unmapped: nil,
            generated: false,
            identityCollision: false,
            partner: nil,
            partnerKey: nil
        )
    }

    @Test("the Modules section and the Coverage section's tables list modules by name in NFC bytes")
    func coverageModules() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let model = try #require(scanned.report.rollups.first { $0.scope == .module && $0.coverage != nil })
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let scan = try Self.modules(scanned.report, replacing: model, by: listed)

                let markdown = MarkdownReport.render(Self.report(scanned, scan: scan))
                let section = IndexReportHarness.section("Modules", of: markdown)
                #expect(Self.cells(section, column: 0, among: listed) == Self.repeated(listing, 1))
                let coverage = MarkdownCoverage.render(scan)
                #expect(Self.cells(coverage, column: 0, among: listed) == Self.repeated(listing, 2))
            }
        }
    }

    @Test("findings of one count are listed by tool, then rule or kind, in NFC bytes")
    func findings() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let part = try #require(scanned.report.rollups.firstIndex { $0.scope == .project && $0.name == "production" })
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let counts = Dictionary(uniqueKeysWithValues: listed.map { ($0, 1) })
                var byName = scanned.report
                byName.rollups[part] = byName.rollups[part].with(findings: counts, kinds: counts, of: "swiftlint")
                var byTool = scanned.report
                for tool in listed {
                    byTool.rollups[part] = byTool.rollups[part].with(findings: ["r": 1], kinds: ["k": 1], of: tool)
                }

                let named = MarkdownReport.render(Self.report(scanned, scan: byName)).components(separatedBy: "\n")
                let tooled = MarkdownReport.render(Self.report(scanned, scan: byTool)).components(separatedBy: "\n")

                #expect(Self.cells(named, column: 2, among: listed) == Self.repeated(listing, 2))
                #expect(Self.cells(tooled, column: 1, among: listed) == Self.repeated(listing, 2))
            }
        }
    }

    @Test("the slowest functions and expressions of one time are listed by key in NFC bytes")
    func slowest() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let records = listed.map { BuildRecordTiming(key: $0, milliseconds: 1, slowestExpression: 1) }
                let build = try BuildReport.sample(records: records, attachments: [])

                let lines = MarkdownIndex.typeCheck(scanned.report, build: build)

                let spans = listed.map(MarkdownCode.span)
                let expected = M4OrderTests.Listing(
                    first: MarkdownCode.span(listing.first),
                    second: MarkdownCode.span(listing.second)
                )
                #expect(Self.cells(lines, column: 0, among: spans) == Self.repeated(expected, 2))
            }
        }
    }

    @Test("the Mutation section lists modules, and mapped mutants' operators, by name in NFC bytes")
    func mutation() throws {
        let scanned = try MutationSnapshots.snapshot(commit: "c1")
        let report = try #require(scanned.report.mutation)
        let model = try #require(scanned.report.rollups.first { $0.scope == .module && $0.mutation != nil })
        let mapped = report.mutants.indices.filter { [.record, .type, .file].contains(report.mutants[$0].place) }
        try #require(mapped.count >= 2)
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let scan = try Self.modules(scanned.report, replacing: model, by: listed)
                var mutants = report.mutants
                for (index, name) in zip(mapped, listed) {
                    mutants[index] = try MarkdownMutationTests.edited(mutants[index]) { $0["operator"] = name }
                }
                let renamed = MutationReport(
                    collectedAt: report.collectedAt,
                    complete: report.complete,
                    listsNotCovered: report.listsNotCovered,
                    mode: report.mode,
                    base: report.base,
                    files: report.files,
                    runs: report.runs,
                    suspectTests: report.suspectTests,
                    mutants: mutants
                )
                let operated = MutationSnapshots.replacing(
                    scanned,
                    git: scanned.info.git,
                    mutation: renamed,
                    run: MutationSnapshots.ran(identity: MutationSnapshots.identity)
                )

                let modules = MarkdownMutation.render(scan)
                #expect(Self.cells(modules, column: 0, among: listed) == Self.repeated(listing, 2))
                let operators = MarkdownMutation.render(operated.report)
                #expect(Self.cells(operators, column: 0, among: listed) == Self.repeated(listing, 1))
            }
        }
    }

    @Test("tiers other than SwiftInferProperties' four follow them by name in NFC bytes")
    func otherTiers() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let properties = PropertyReport(
                    candidates: listed.enumerated().map { Self.candidate($1, identity: "0x\($0)") },
                    orphanDecisions: nil,
                    orphanVerifyRecords: nil,
                    crossTargetDuplicates: 0,
                    crossTargetConflicts: 0,
                    identityCollisions: 0,
                    joinInputs: .init(decisions: nil, interactionDecisions: nil, verifyEvidence: nil),
                    seiRevision: nil
                )
                let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(properties))
                let scan = try MarkdownMutationTests.edited(scanned.report) { $0["properties"] = object }

                let lines = MarkdownProperties.render(scan)

                let tiers = lines.filter { $0.hasPrefix("| ") }.map { $0.components(separatedBy: " | ")[0] }
                #expect(tiers.prefix(6) == ["| Tier", "| ---", "| Strong", "| Likely", "| Possible", "| Advisory"])
                #expect(Self.cells(lines, column: 0, among: listed) == Self.repeated(listing, 1))
            }
        }
    }
}
