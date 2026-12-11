//
//  TypeDiffTests+Predates.swift
//  SwiftStatsCoreTests
//
//  When the per-type block is empty (M7b, design §8.2, D10): `swiftstats`
//  not compared gives no block whatever the types, its reason gaining
//  "; the <older|newer> snapshot predates M7b" for each side without
//  syntax coupling; `swiftstats` compared with a side lacking it (two
//  pre-M7b snapshots of one older build, or a synthetic one) gives the
//  "per-type coupling not compared" warning per side, a pre-M7b snapshot
//  diffed with itself both. A type change alone makes a diff non-empty,
//  and the JSON is schema 5 with the block's entries as design §8.2
//  shapes them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension TypeDiffTests {
    /// The `swiftstats` collector's comparison in `diff`.
    static func own(_ diff: SnapshotDiffReport) -> CollectorComparison? {
        diff.collectors.first { $0.name == SwiftStatsCollector.name }
    }

    @Test("""
        swiftstats not compared gives no type block, and its reason says which snapshots predate M7b, \
        older first
        """)
    func predatesNotCompared() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let base = try Self.base(in: made)
        let coupling = SyntaxTypeSamples.stored([SyntaxTypeSamples.type("Core", "Box")])
        let other = SyntaxTypeSamples.stored([SyntaxTypeSamples.type("Core", "Other")])
        let options = ["swiftlint ignores case statements: false", "coupling platform table: other"]
        let newer = { (block: StoredSyntaxCoupling?) in
            Self.replacing(base, syntaxCoupling: block, options: options)
        }

        let both = SnapshotDiff.diff(Self.replacing(base, syntaxCoupling: coupling), newer(other))
        let older = SnapshotDiff.diff(Self.replacing(base, syntaxCoupling: nil), newer(other))
        let neither = SnapshotDiff.diff(Self.replacing(base, syntaxCoupling: nil), newer(nil))
        let onlyNewer = SnapshotDiff.diff(Self.replacing(base, syntaxCoupling: coupling), newer(nil))

        #expect(Self.own(both)?.outcome == .notComparable && Self.own(both)?.reason == "different options")
        #expect(Self.own(older)?.reason == "different options; the older snapshot predates M7b")
        #expect(Self.own(neither)?.reason
            == "different options; the older snapshot predates M7b; the newer snapshot predates M7b")
        #expect(Self.own(onlyNewer)?.reason == "different options; the newer snapshot predates M7b")
        for diff in [both, older, neither, onlyNewer] {
            #expect(diff.types.isEmpty && diff.functions.isEmpty && diff.rollups.isEmpty)
            #expect(diff.warnings.contains { $0.hasPrefix("per-type coupling") } == false)
            #expect(diff.collectors.filter { $0.name != SwiftStatsCollector.name }
                .allSatisfy { $0.reason?.contains("predates M7b") != true })
        }
    }

    @Test("swiftstats compared with a side lacking syntax coupling warns per side, and the block stays empty")
    func predatesCompared() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let base = try Self.base(in: made)
        let coupling = SyntaxTypeSamples.stored([SyntaxTypeSamples.type("Core", "Box")])
        let with = Self.replacing(base, syntaxCoupling: coupling)
        let without = Self.replacing(base, syntaxCoupling: nil)

        let older = SnapshotDiff.diff(without, with, sameSnapshot: true)
        let newer = SnapshotDiff.diff(with, without, sameSnapshot: true)
        let neither = SnapshotDiff.diff(without, without, sameSnapshot: true)

        #expect(Self.own(older)?.outcome == .compared && Self.own(older)?.reason == nil)
        #expect(older.warnings == ["per-type coupling not compared: the older snapshot predates M7b"])
        #expect(newer.warnings == ["per-type coupling not compared: the newer snapshot predates M7b"])
        #expect(neither.warnings == [
            "per-type coupling not compared: the newer snapshot predates M7b",
            "per-type coupling not compared: the older snapshot predates M7b"
        ])
        let blocksEmpty = [older, newer, neither].allSatisfy(\.types.isEmpty)
        #expect(blocksEmpty)
    }

    @Test("a type change alone makes a diff non-empty; the JSON is schema 5 with design §8.2's entry shape")
    func isEmptyAndJSON() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        var changed = SyntaxTypeSamples.Values()
        changed.nom = 8
        let old = [SyntaxTypeSamples.type("Core", "Box")]

        let same = try Self.diff(old, old, in: made)
        let diff = try Self.diff(old, [SyntaxTypeSamples.type("Core", "Box", changed)], in: made)

        #expect(same.isEmpty && same.types.isEmpty)
        #expect(diff.isEmpty == false)
        #expect(diff.families.isEmpty && diff.functions.isEmpty && diff.rollups.isEmpty && diff.bundles == nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let object = try #require(try JSONSerialization.jsonObject(with: encoder.encode(diff)) as? [String: Any])
        let entries = try #require(object["types"] as? [[String: Any]])
        #expect(object["schemaVersion"] as? Int == 5 && SnapshotDiffReport.currentSchemaVersion == 5)
        #expect(entries.count == 1 && Set(entries[0].keys) == ["facts", "identity", "metrics", "status"])
        let identity = try #require(entries[0]["identity"] as? [String: String])
        #expect(identity == [
            "module": "Core", "typePath": "Box", "typeFile": "", "kindClass": "nominal", "localTo": ""
        ])
        #expect(entries[0]["status"] as? String == "changed")
        let metric = try #require((entries[0]["metrics"] as? [[String: Any]])?.first)
        #expect(metric["metric"] as? String == "nom" && metric["direction"] as? String == "lower-is-better")
        #expect(try JSONDecoder().decode(SnapshotDiffReport.self, from: encoder.encode(diff)) == diff)
    }
}
