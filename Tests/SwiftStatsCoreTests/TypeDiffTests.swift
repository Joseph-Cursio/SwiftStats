//
//  TypeDiffTests.swift
//  SwiftStatsCoreTests
//
//  The diff's per-type block (M7b, design §8.2, §9.2; step 8a), on
//  in-memory pairs of stored syntax coupling: types pair by their full
//  identity, never by part of it; a changed type carries the ten metrics
//  that moved, by name, with their directions, a null on either side and
//  a renumbered cycle giving none; kind and LCOM4-definedness changes are
//  facts; the block is empty, and says why, when `swiftstats` doesn't
//  compare or a snapshot predates M7b; and a type change alone makes a
//  diff non-empty. The end-to-end diff of two scans is
//  `TypeDiffTests+Scan`; the Markdown table `TypeDiffTests+Markdown`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The diff's per-type block.
@Suite("Type diff")
struct TypeDiffTests {
    /// The store's file name prefix.
    static let storePrefix = "TypeDiff"

    /// A stored scan of a small library, as the base of each in-memory pair.
    static func base(in made: TemporaryStore) throws -> StoredSnapshot {
        try SnapshotHarness.stored(SyntaxCouplingStoreTests.shapes, commit: "c1", in: made.store)
    }

    /// `stored` with `syntaxCoupling` as its syntax coupling.
    static func replacing(_ stored: StoredSnapshot, syntaxCoupling: StoredSyntaxCoupling?) -> StoredSnapshot {
        replacing(stored, syntaxCoupling: syntaxCoupling, options: [])
    }

    /// `stored` with `syntaxCoupling` as its syntax coupling and `options`
    /// as its `swiftstats` options, unless empty.
    static func replacing(
        _ stored: StoredSnapshot,
        syntaxCoupling: StoredSyntaxCoupling?,
        options: [String]
    ) -> StoredSnapshot {
        let collectors = stored.info.collectors.map { run in
            guard run.name == SwiftStatsCollector.name, options.isEmpty == false else {
                return run
            }
            return CollectorRunInfo(
                name: run.name,
                state: run.state,
                reason: run.reason,
                version: run.version,
                identity: run.identity,
                identityLabel: run.identityLabel,
                options: options,
                durationMilliseconds: run.durationMilliseconds
            )
        }
        let info = SnapshotInfo(
            package: stored.info.package,
            git: stored.info.git,
            date: stored.info.date,
            toolchain: stored.info.toolchain,
            collectors: collectors
        )
        return StoredSnapshot(
            id: stored.id,
            info: info,
            reportSchemaVersion: stored.reportSchemaVersion,
            functions: stored.functions,
            findings: stored.findings,
            rollups: stored.rollups,
            history: stored.history,
            familyHistory: stored.familyHistory,
            scanFacts: stored.scanFacts,
            candidates: stored.candidates,
            lawChecks: stored.lawChecks,
            cloneClasses: stored.cloneClasses,
            historyCommits: stored.historyCommits,
            familyChanges: stored.familyChanges,
            couplingPairs: stored.couplingPairs,
            coverage: stored.coverage,
            mutation: stored.mutation,
            index: stored.index,
            build: stored.build,
            deadCode: stored.deadCode,
            executableTargets: stored.executableTargets,
            syntaxCoupling: syntaxCoupling
        )
    }

    /// The diff of `base` holding `old` types with `base` holding `new`
    /// ones, one stored snapshot on both sides, so `swiftstats` compares.
    static func diff(
        _ old: [SyntaxTypeValues],
        _ new: [SyntaxTypeValues],
        in made: TemporaryStore
    ) throws -> SnapshotDiffReport {
        let base = try base(in: made)
        return SnapshotDiff.diff(
            replacing(base, syntaxCoupling: SyntaxTypeSamples.stored(old)),
            replacing(base, syntaxCoupling: SyntaxTypeSamples.stored(new)),
            sameSnapshot: true
        )
    }

    /// Each metric delta as `metric before → after (direction)`.
    static func texts(_ metrics: [MetricDelta]) -> [String] {
        metrics.map { delta in
            let numbers = [delta.before, delta.after].map { $0.map { String(Int($0)) } ?? "nil" }
            return "\(delta.metric) \(numbers[0]) → \(numbers[1]) (\(delta.direction.rawValue))"
        }
    }

    @Test("types pair by their full identity: a different file, kind class or local-to key is another type")
    func pairingByFullIdentity() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let plain = SyntaxTypeSamples.identity("Core", "Box")
        let old = [
            plain,
            SyntaxTypeSamples.identity("Core", "Box", localTo: "Core::f()"),
            SyntaxTypeSamples.identity("Core", "Item", typeFile: "A.swift")
        ]
        let new = [
            plain,
            SyntaxTypeSamples.group("Core", "Box"),
            SyntaxTypeSamples.identity("Core", "Box", localTo: "Core::g()"),
            SyntaxTypeSamples.identity("Core", "Item", typeFile: "B.swift"),
            SyntaxTypeSamples.identity("Ext", "Box")
        ]

        let diff = try Self.diff(
            old.map { SyntaxTypeSamples.type($0) },
            new.map { SyntaxTypeSamples.type($0) },
            in: made
        )

        #expect(diff.types.map(\.identity) == [new[1], old[1], new[2], old[2], new[3], new[4]])
        #expect(diff.types.map(\.status) == [.added, .removed, .added, .removed, .added, .added])
        #expect(diff.types.allSatisfy { $0.metrics.isEmpty && $0.facts.isEmpty })
        #expect(diff.types.contains { $0.identity == plain } == false)
        #expect(diff.warnings.isEmpty)
    }

    @Test("a changed type carries each of the ten metrics that moved, by name, with design §8.2's directions")
    func deltasAndDirections() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        var changed = SyntaxTypeSamples.Values()
        (changed.nom, changed.wmcCognitive, changed.wmcDecisions, changed.lcom4) = (7, 8, 10, 2)
        (changed.ceTotal, changed.cycle, changed.caWithinModule) = (1, 3, 6)
        (changed.ceFamily, changed.noa, changed.unresolved) = (2, 3, ["Gone", "Lost"])

        let diff = try Self.diff(
            [SyntaxTypeSamples.type("Core", "Box")],
            [SyntaxTypeSamples.type("Core", "Box", changed)],
            in: made
        )

        let entry = try #require(diff.types.first)
        #expect(diff.types.count == 1 && entry.status == .changed && entry.facts.isEmpty)
        #expect(Self.texts(entry.metrics) == [
            "caWithinModule 5 → 6 (neutral)", "ceFamily 4 → 2 (neutral)", "ceTotal 3 → 1 (lower-is-better)",
            "inCycle 0 → 1 (lower-is-better)", "lcom4 1 → 2 (lower-is-better)", "noa 2 → 3 (neutral)",
            "nom 6 → 7 (lower-is-better)", "unresolvedTypeRefs 0 → 2 (neutral)", "wmcCognitive 9 → 8 (lower-is-better)",
            "wmcDecisions 7 → 10 (lower-is-better)"
        ])
        #expect(entry.metrics.map(\.verdict) == [
            .neutral, .neutral, .better, .worse, .worse, .neutral, .worse, .neutral, .better, .worse
        ])
    }

    @Test("a renumbered cycle, an unchanged type or a null LCOM4 on both sides is no delta, so the type isn't listed")
    func noDelta() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        var first = SyntaxTypeSamples.Values()
        first.cycle = 1
        var renumbered = first
        renumbered.cycle = 4
        var stateless = SyntaxTypeSamples.Values()
        (stateless.lcom4, stateless.nullReason) = (nil, .noStateUse)
        let old = [SyntaxTypeSamples.type("Core", "Ping", first), SyntaxTypeSamples.type("Core", "Free", stateless)]
        let unchanged = SyntaxTypeSamples.type(SyntaxTypeSamples.identity("Core", "Kept"))
        let new = [
            SyntaxTypeSamples.type("Core", "Ping", renumbered), SyntaxTypeSamples.type("Core", "Free", stateless)
        ]

        let diff = try Self.diff(old + [unchanged], new + [unchanged], in: made)

        #expect(diff.types.isEmpty)
        #expect(diff.isEmpty)
        #expect(TypeMetrics.values(of: SyntaxTypeSamples.type("Core", "Free", stateless))["lcom4"] == nil)
    }

    @Test("""
        a kind change and LCOM4 becoming or ceasing to be defined, or changing its null reason, are facts, \
        kind first; two numbers are a delta
        """)
    func facts() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let base = SyntaxTypeSamples.Values()
        var asClass = base
        asClass.kind = .classType
        var stateless = base
        (stateless.lcom4, stateless.nullReason) = (nil, .noStateUse)
        var single = base
        (single.lcom4, single.nullReason) = (nil, .fewerThanTwoMembers)
        var empty = base
        (empty.lcom4, empty.nullReason) = (nil, .noStoredProperties)
        var classStateless = stateless
        classStateless.kind = .classType
        let pairs = [
            ("Kind", base, asClass), ("Defined", stateless, base), ("Undefined", base, single),
            ("Reason", empty, stateless), ("Both", base, classStateless), ("Same", stateless, stateless)
        ]

        let diff = try Self.diff(
            pairs.map { SyntaxTypeSamples.type("Core", $0.0, $0.1) },
            pairs.map { SyntaxTypeSamples.type("Core", $0.0, $0.2) },
            in: made
        )

        let facts = Dictionary(diff.types.map { ($0.identity.typePath, $0.facts) }) { first, _ in first }
        #expect(facts == [
            "Kind": ["kind: struct → class"],
            "Defined": ["lcom4: no_state_use → 1"],
            "Undefined": ["lcom4: 1 → fewer_than_two_members"],
            "Reason": ["lcom4: no_stored_properties → no_state_use"],
            "Both": ["kind: struct → class", "lcom4: 1 → no_state_use"]
        ])
        #expect(diff.types.allSatisfy { $0.status == .changed && $0.metrics.isEmpty })
        #expect(diff.types.map(\.identity.typePath) == ["Both", "Defined", "Kind", "Reason", "Undefined"])
    }
}
