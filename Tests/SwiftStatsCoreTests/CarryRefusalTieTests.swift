//
//  CarryRefusalTieTests.swift
//  SwiftStatsCoreTests
//
//  A carry refusal names the first key, family, type or path that differs
//  in NFC by its bytes (decided 2026-12-08), so the one named never
//  depends on the order a set or a dictionary gives: coverage's and
//  mutation's held keys and added keys, and the index's held keys, added
//  keys, families, types and files. Each example names both pairs of
//  `NFCPairs`, handed over both ways round where a list is handed over.
//  A respelled prefix shows a pick that followed a set's order; the Hangul
//  pair shows `String <`'s wrong way round. Paths here don't end in
//  `.swift`, which `String <` would sort right.
//

@testable import SwiftStatsCore
import Testing

/// Which key, family, type or path a carry refusal names.
@Suite("Carry refusal ties in NFC")
struct CarryRefusalTieTests {
    /// The span every record and type is given.
    static let range = FindingMapperTests.span((3, 5), (5, 6))

    /// Each pair, as its texts in NFC-byte order and reversed, with the
    /// first of the pair.
    static var listings: [(texts: [String], first: String)] {
        NFCPairs.pairs.flatMap { pair in
            [([pair.first, pair.second], pair.first), ([pair.second, pair.first], pair.first)]
        }
    }

    /// Production records keyed `Lib::<text>` for each of `texts`.
    static func records(_ texts: [String]) -> [FunctionRecord] {
        texts.map { FindingMapperTests.record("Lib::" + $0, range: range) }
    }

    /// Held coverage at `c1` of records keyed `keys`, whose spans are
    /// `spans`, mapped and linked by this build's rules.
    private static func heldCoverage(keys: [String], spans: [String: HeldCoverage.Span]) -> HeldCoverage {
        let records = keys.map { key in
            CoverageRecord(
                key: key,
                lines: nil,
                regions: nil,
                testTargets: [],
                reason: "no coverage data",
                link: nil,
                linkedTests: nil
            )
        }
        let report = CoverageReport(
            records: records,
            attachments: [],
            unmapped: [],
            dropped: CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 0),
            bundles: [],
            tests: "passed",
            saturated: [],
            files: []
        )
        return HeldCoverage(
            git: CarrySamples.clean,
            run: CarrySamples.run,
            coverage: StoredCoverage(collectedAt: "2026-12-08T00:00:00Z", report: report),
            warnings: [],
            spans: spans
        )
    }

    @Test("coverage's refusal names the held key and the added key first in NFC bytes")
    func coverageKeys() {
        for listing in Self.listings {
            let keys = listing.texts.map { "Lib::" + $0 }
            let first = "Lib::" + listing.first

            let gone = CoverageCarry.refusal(
                of: Self.heldCoverage(keys: keys, spans: [:]),
                git: CarrySamples.clean,
                records: []
            )
            let added = CoverageCarry.refusal(
                of: Self.heldCoverage(keys: [], spans: [:]),
                git: CarrySamples.clean,
                records: Self.records(listing.texts)
            )

            #expect(Array((gone ?? "").utf8) == Array("`\(first)` names no record now".utf8))
            #expect(Array((added ?? "").utf8) == Array("`\(first)` has no coverage".utf8))
        }
    }

    @Test("mutation's refusal names the held key and the added key first in NFC bytes")
    func mutationKeys() throws {
        let results = try MutationCarrySamples.results()
        let template = try #require(results.mutants.first { $0.place == .record })
        for listing in Self.listings {
            let mutants = try listing.texts.map { text in
                var row = MutantRow(template, ordinal: 0, snapshotId: 0)
                row.owner = "Lib::" + text
                return try row.mutant
            }
            let report = { (mutants: [Mutant]) in
                MutationReport(
                    collectedAt: results.collectedAt,
                    complete: true,
                    listsNotCovered: false,
                    mode: .full,
                    base: nil,
                    files: [],
                    runs: [],
                    suspectTests: [],
                    mutants: mutants
                )
            }
            let held = { (mutants: [Mutant]) in
                HeldMutation(
                    git: MutationCarrySamples.clean,
                    run: MutationCarrySamples.run,
                    results: StoredMutation(report: report(mutants)),
                    warnings: [],
                    spans: [:]
                )
            }
            let first = "Lib::" + listing.first

            let gone = MutationCarry.refusal(of: held(mutants), git: MutationCarrySamples.clean, records: [], files: [])
            let added = MutationCarry.refusal(
                of: held([]),
                git: MutationCarrySamples.clean,
                records: Self.records(listing.texts),
                files: []
            )

            #expect(Array((gone ?? "").utf8) == Array("`\(first)` names no record now".utf8))
            #expect(Array((added ?? "").utf8) == Array("`\(first)` has no mutation results".utf8))
        }
    }
}
