//
//  DiffOrderTests.swift
//  SwiftStatsCoreTests
//
//  `diff`'s orders compare texts in NFC by their bytes (decided
//  2026-12-08): families, records, warnings and metric deltas, the
//  families a snapshot forms and their members, the matcher's rule 1 and
//  USR orders, USR changes, test bundles, and the line tie of records
//  paired in source order. Each example lists both pairs of `NFCPairs`
//  both ways round, at the end of the texts compared, and compares UTF-8
//  bytes. A respelled prefix shows an order that followed the listing;
//  the Hangul pair shows `String <`'s wrong way round. Roll-up names are
//  sorted the same way, but their identity ends in a metric name, past
//  which `String <` already agrees, so no example can show it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// `diff`'s orders, in NFC.
@Suite("Diff orders in NFC")
struct DiffOrderTests {
    /// Each pair of `NFCPairs`, with both listings of it.
    private static var listings: [M4OrderTests.Listing] {
        M4OrderTests.listings
    }

    /// The UTF-8 bytes of each of `texts`.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// A production function row keyed `key` in `file`, starting on
    /// `line`, under `parent`, with body hash `hash` and `stripped` lines.
    private static func row(
        _ key: String,
        file: String = "F",
        line: Int = 1,
        parent: String? = nil,
        hash: String = "0a0a0a0a0a0a0a0a",
        stripped: Int = 1
    ) -> FunctionRow {
        var row = FunctionRow(
            FindingMapperTests.record(key, range: FindingMapperTests.span((line, 1), (line, 1))),
            snapshotId: 0
        )
        row.file = file
        row.parentKey = parent
        row.bodyHash = hash
        row.strippedLines = stripped
        return row
    }

    /// The diff from `old` to `new`, each a stored snapshot of a package
    /// with no functions, with those rows added.
    private static func diff(_ old: [FunctionRow], _ new: [FunctionRow]) throws -> SnapshotDiffReport {
        let directory = try SnapshotHarness.temporaryDirectory("DiffOrder")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try SnapshotStore(at: directory.appendingPathComponent("stats.sqlite"))
        let base = try SnapshotHarness.stored(["Sources/Lib/Lib.swift": "struct Bag {}\n"], commit: "c1", in: store)
        try #require(base.functions.isEmpty)
        return SnapshotDiff.diff(SnapshotDiffPBT.adding(old, to: base), SnapshotDiffPBT.adding(new, to: base))
    }

    @Test("diff lists families, records, metric deltas and warnings by their texts in NFC bytes")
    func diffLists() throws {
        for listing in Self.listings {
            for texts in listing.listed {
                let (first, second) = (listing.first, listing.second)
                // Matched by key, one more stripped line each: metric deltas.
                let measured = texts.map { Self.row($0) }
                // Held twice in the older snapshot: a warning each, removed.
                let shared = texts.flatMap { text in ["F1", "F2"].map { Self.row("=" + text, file: $0) } }
                // Matched by key, its records' bodies changed.
                let nested = texts.map { Self.row("M / " + $0, parent: "M", hash: "1") }
                let changed = texts.map { Self.row("M / " + $0, parent: "M", hash: "2") }
                // Only in the newer snapshot.
                let added = texts.map { Self.row("+" + $0) }

                let report = try Self.diff(
                    measured + shared + [Self.row("M")] + nested,
                    measured.map { Self.row($0.key, stripped: 2) } + [Self.row("M")] + changed + added
                )

                #expect(report.families.map { Array("\($0.key) \(SnapshotDiff.file(of: $0))".utf8) } == Self.bytes([
                    "+\(first) F", "+\(second) F", "=\(first) F1", "=\(first) F2", "=\(second) F1", "=\(second) F2",
                    "M F"
                ]))
                let family = try #require(report.families.last)
                #expect(Self.bytes(family.records) == Self.bytes(["M", "M / \(first)", "M / \(second)"]))
                #expect(Self.bytes(family.changedRecords) == Self.bytes(["M / \(first)", "M / \(second)"]))
                #expect(Self.bytes(report.functions.map(\.key)) == Self.bytes([first, second]))
                #expect(Self.bytes(report.warnings)
                    == Self.bytes(["=" + first, "=" + second].map(FamilyMatcher.sharedKeyWarning)))
            }
        }
    }

    @Test("a snapshot's families come by id, then file, in NFC bytes, and their members by key")
    func families() {
        for listing in Self.listings {
            for texts in listing.listed {
                let byID = FunctionFamily.families(texts.map { Self.row($0) })
                let byFile = FunctionFamily.families(texts.map { Self.row("f", file: $0) })
                let members = FunctionFamily.families(
                    [Self.row("R")] + texts.map { Self.row("R / " + $0, parent: "R") }
                )

                #expect(Self.bytes(byID.map(\.id)) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(byFile.map(\.file)) == Self.bytes([listing.first, listing.second]))
                #expect(members.count == 1)
                #expect(Self.bytes(members.flatMap { $0.members.map(\.key) })
                    == Self.bytes(["R", "R / \(listing.first)", "R / \(listing.second)"]))
            }
        }
    }

    @Test("the matcher's warnings and rule 1 matches come by key, and its USR matches by USR, in NFC bytes")
    func matchOrder() {
        for listing in Self.listings {
            for texts in listing.listed {
                let keyed = FamilyMatcher.match(
                    old: FunctionFamily.families(texts.map { Self.row($0) }),
                    new: FunctionFamily.families(texts.reversed().map { Self.row($0) })
                )
                let usrs = IndexFacts(
                    old: Dictionary(uniqueKeysWithValues: texts.map { ("old " + $0, $0) }),
                    new: Dictionary(uniqueKeysWithValues: texts.map { ("new " + $0, $0) })
                )
                let byUSR = FamilyMatcher.match(
                    old: FunctionFamily.families(texts.map { Self.row("old " + $0) }),
                    new: FunctionFamily.families(texts.map { Self.row("new " + $0) }),
                    usrs: usrs
                )
                // Each key held twice: a warning each.
                let twice = texts.flatMap { text in ["F1", "F2"].map { Self.row(text, file: $0) } }
                let shared = FamilyMatcher.match(old: FunctionFamily.families(twice), new: [])

                #expect(keyed.matches.map(\.method) == [.key, .key])
                #expect(Self.bytes(keyed.matches.map(\.old.id)) == Self.bytes([listing.first, listing.second]))
                #expect(byUSR.matches.map(\.method) == [.usr, .usr])
                #expect(Self.bytes(byUSR.matches.map(\.old.id))
                    == Self.bytes(["old " + listing.first, "old " + listing.second]))
                #expect(Self.bytes(shared.warnings)
                    == Self.bytes([listing.first, listing.second].map(FamilyMatcher.sharedKeyWarning)))
            }
        }
    }

    @Test("USR changes come by key in NFC bytes")
    func usrChanges() {
        for listing in Self.listings {
            for texts in listing.listed {
                let facts = IndexFacts(
                    old: Dictionary(uniqueKeysWithValues: texts.map { ($0, "s:before") }),
                    new: Dictionary(uniqueKeysWithValues: texts.map { ($0, "s:after") })
                )

                let changes = facts.changes(texts.map { (Self.row($0), Self.row($0)) })

                #expect(Self.bytes(changes.map(\.key)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("test bundles added and removed come in NFC bytes")
    func bundles() {
        let coverage = { (bundles: [String]) in
            StoredCoverage(
                collectedAt: "2026-12-08T00:00:00Z",
                report: CoverageReport(
                    records: [],
                    attachments: [],
                    unmapped: [],
                    dropped: CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 0),
                    bundles: bundles,
                    tests: "passed",
                    saturated: [],
                    files: []
                )
            )
        }
        for listing in Self.listings {
            for texts in listing.listed {
                let added = CoverageBundleChange(old: coverage(["Base"]), new: coverage(["Base"] + texts))
                let removed = CoverageBundleChange(old: coverage(texts + ["Base"]), new: coverage(["Base"]))

                #expect(Self.bytes(added?.added ?? []) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(removed?.removed ?? []) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("records paired by line break a tie on line by key in NFC bytes, however each side lists them")
    func lineTie() {
        // One key's two spellings, the second with a sibling number, so
        // they share a group once sibling numbers are set aside.
        let keys = ["f / \u{1100}\u{1161}", "f / \u{AC00} #2"]
        let family = { (rows: [FunctionRow]) in
            FunctionFamily(id: "f", root: rows[0], members: rows)
        }
        for listed in [keys, keys.reversed()] {
            // On one line, with bodies no other row holds, so they pair by line.
            let old = family([Self.row("f")] + listed.enumerated().map { offset, key in
                Self.row(key, line: 5, parent: "f", hash: "o\(offset)")
            })
            let new = family([Self.row("f")] + listed.reversed().enumerated().map { offset, key in
                Self.row(key, line: 5, parent: "f", hash: "n\(offset)")
            })

            let pairs = MemberPairing.pair(old, new).pairs

            #expect(pairs.map { Self.bytes([$0.0.key, $0.1.key]) } == [
                Self.bytes(["f", "f"]), Self.bytes([keys[0], keys[0]]), Self.bytes([keys[1], keys[1]])
            ])
        }
    }
}
