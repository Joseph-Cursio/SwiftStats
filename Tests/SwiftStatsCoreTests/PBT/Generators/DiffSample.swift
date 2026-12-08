//
//  DiffSample.swift
//  SwiftStatsCoreTests
//
//  The Samples the snapshot diff properties diff (design §4.5, P12.7; U4:
//  no snapshot generator): each a scan of a Samples package holding the
//  Samples' blocks, as the store, carry and diff tests make them, and
//  variants of three of them with a function removed, renamed or grown,
//  so pairs of them add, remove, match and change families:
//  `IndexStoreSamples`' library with its T1 blocks and coupling pairs;
//  every block of the Samples (`StoreSampleBase`); the shapes package with
//  its coverage (`CarrySamples`), without its helper, with `total()`, a
//  body of one stripped line, renamed `sum()` and laid out over four (the
//  body hash ignores layout, so only U7's "both sides" keeps it unmatched
//  both ways), with `kit()` and `total()` grown a branch and its coverage
//  from a `KitTests` bundle in place of `LibTests` (two matched functions'
//  metrics and the test bundles changed), and with two computed properties'
//  accessors split over two files, so two families hold each key, one
//  property's bodies one stripped line each and the other's two (the body
//  hash matches only the second's); the Coverage fixture with its recorded
//  SwiftMutator run (`MutationCarrySamples`), without `neverCalled()`, and
//  with a changed file's results unresolved, so they leave files out; and
//  `IndexCarrySamples`' package with its T1 results, and with `open()`, a
//  body of two stripped lines, renamed `opened()` and `two()`, a body of
//  none, renamed `three()`. The Samples record no build identity for their
//  T1 runs, so their index, build and dead code compare only within one
//  stored snapshot (PRD §6.6); the identified variants give every run that
//  ran one, so the index compares between two and matches by USR.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A Samples snapshot to diff.
enum DiffSample: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// Every block of the Samples on `IndexStoreSamples`' library
    /// (`StoreSampleBase`).
    case everyBlock
    /// The Coverage fixture with its recorded SwiftMutator run.
    case fixtureMutation
    /// The Coverage fixture with the run, `Counter.swift`'s results
    /// unresolved, as a merge that couldn't place them gives them.
    case fixtureUnresolved
    /// The Coverage fixture without `neverCalled()`, with the run.
    case fixtureWithoutNeverCalled
    /// `IndexCarrySamples`' package with its T1 results.
    case indexCarry
    /// `indexCarry` with a build identity for each run that ran.
    case indexCarryIdentified
    /// That package with `open()` and `two()` renamed.
    case indexCarryRenamed
    /// `indexCarryRenamed` with a build identity for each run that ran.
    case indexCarryRenamedIdentified
    /// `IndexStoreSamples`' library, its T1 blocks and coupling pairs.
    case libraryT1
    /// The shapes package with its coverage.
    case shapesCoverage
    /// The shapes package with `kit()` and `total()` grown a branch, its
    /// coverage from `grownBundles`.
    case shapesGrown
    /// The shapes package with `total()` renamed `sum()` and laid out
    /// over four lines, with its coverage.
    case shapesReflowed
    /// The shapes package without its helper, with its coverage.
    case shapesWithoutHelper
    /// The shapes package with `Bag.split`'s and `Bag.spread`'s accessors
    /// split over two files (`splitAccessors`), without coverage.
    case sharedAccessorKey

    /// The identity the identified variants give each run that ran.
    static let identity = "sha256:diff-sample"

    /// The shapes package's library path.
    static let shapesLibPath = "Sources/Lib/Lib.swift"
    /// The shapes package's `Kit` path.
    static let shapesKitPath = "Sources/Kit/Kit.swift"
    /// `kit()` grown a branch: more stripped lines, a decision, nesting.
    static let grownKit = "public func kit() -> Int {\n    if Bool.random() {\n        return 2\n    }\n"
        + "    return 3\n}\n"
    /// `total()` grown a branch: more stripped lines, a decision, nesting.
    static let grownTotal = "public func total() -> Int {\n        if items.isEmpty {\n            return 0\n"
        + "        }\n        return items.reduce(0, +)\n    }"
    /// The test bundles `shapesGrown`'s coverage ran: `KitTests` in place
    /// of the shapes coverage's `LibTests`.
    static let grownBundles = ["KitTests"]
    /// The shapes package's `total()`, its body on one line.
    static let total = "public func total() -> Int {\n        items.reduce(0, +)\n    }"
    /// `total()` renamed `sum()`, the same tokens laid out over four lines.
    static let reflowedSum = "public func sum() -> Int {\n        items.reduce(\n"
        + "            0,\n            +\n        )\n    }"
    /// The shapes package's library file with `total` replaced by
    /// `reflowedSum`.
    static let reflowedLibrary = (CoverageSamples.shapesFiles[shapesLibPath] ?? "")
        .replacingOccurrences(of: total, with: reflowedSum)

    /// The shapes package's library file with `total` replaced by
    /// `grownTotal`.
    static let grownLibrary = (CoverageSamples.shapesFiles[shapesLibPath] ?? "")
        .replacingOccurrences(of: total, with: grownTotal)
    /// Two more `Lib` files, one with the getters of `Bag.split` and
    /// `Bag.spread` and one with their setters: code the compiler rejects,
    /// which the scanner accepts. The records' keys differ by accessor, so
    /// `KeyCollisions` leaves them, and each property's two families, one
    /// per file, hold one key, which rule 1 leaves to the later rules (PRD
    /// §6.6). `split`'s bodies are one stripped line each, so the body hash
    /// can't match them (rule 4); `spread`'s are two each and differ, so
    /// each of its families has a body hash no other family holds, and the
    /// body hash matches it (decided 2026-12-04).
    static let splitAccessors = [
        "Sources/Lib/SplitA.swift": "extension Bag {\n    var split: Int {\n        get {\n            1\n"
            + "        }\n    }\n    var spread: Int {\n        get {\n            let base = items.count\n"
            + "            return base * 2\n        }\n    }\n}\n",
        "Sources/Lib/SplitB.swift": "extension Bag {\n    var split: Int {\n        set {\n"
            + "            print(newValue)\n        }\n    }\n    var spread: Int {\n        set {\n"
            + "            let half = newValue / 2\n            print(half)\n        }\n    }\n}\n"
    ]
    /// The shapes package's targets, `Lib` listing `splitAccessors` too.
    static let splitTargets = CoverageSamples.shapesTargets.map { target in
        guard target.name == "Lib" else {
            return target
        }
        let added = splitAccessors.keys.map { String($0.dropFirst(target.path.count + 1)) }
        return DescribedTarget(
            name: target.name,
            type: target.type,
            moduleType: target.moduleType,
            path: target.path,
            sources: target.sources + added.sorted(),
            targetDependencies: target.targetDependencies
        )
    }

    /// `IndexCarrySamples`' library file with `open()` renamed `opened()`
    /// and `two()` renamed `three()`.
    static let renamedLibrary = (IndexCarrySamples.files[IndexCarrySamples.libPath] ?? "")
        .replacingOccurrences(of: "func open()", with: "func opened()")
        .replacingOccurrences(of: "func two()", with: "func three()")

    /// The sample, as a test case's name shows it.
    var testDescription: String {
        rawValue
    }

    /// The files a shapes sample replaces in the shapes package: none for
    /// the others.
    var shapesFiles: [String: String] {
        switch self {
        case .shapesReflowed:
            [Self.shapesLibPath: Self.reflowedLibrary]

        case .shapesGrown:
            [Self.shapesKitPath: Self.grownKit, Self.shapesLibPath: Self.grownLibrary]

        case .shapesWithoutHelper:
            CarrySamples.withoutHelper

        default:
            [:]
        }
    }

    /// `snapshot` with `identity` for each run that ran without one.
    static func identified(_ snapshot: ScannedSnapshot) -> ScannedSnapshot {
        let unnamed = snapshot.info.collectors.filter { $0.state == .ran && $0.identity == nil }
        let info = unnamed.reduce(snapshot.info) { info, run in
            info.with(run: CollectorRunInfo(
                name: run.name,
                state: run.state,
                reason: run.reason,
                version: run.version,
                identity: identity,
                identityLabel: run.identityLabel,
                options: run.options,
                durationMilliseconds: run.durationMilliseconds
            ))
        }
        return ScannedSnapshot(info: info, report: snapshot.report)
    }

    /// `coverage` with `bundles` as its test bundles.
    static func rebundled(_ coverage: CoverageReport, _ bundles: [String]) -> CoverageReport {
        CoverageReport(
            records: coverage.records,
            attachments: coverage.attachments,
            unmapped: coverage.unmapped,
            dropped: coverage.dropped,
            bundles: bundles,
            tests: coverage.tests,
            saturated: coverage.saturated,
            files: coverage.files
        )
    }

    /// `IndexCarrySamples`' package with `files` replacing some of its
    /// files, holding its T1 results.
    private static func indexCarry(_ files: [String: String]) throws -> ScannedSnapshot {
        let date = SnapshotHarness.date
        let scanned = try IndexCarrySamples.scan(git: IndexCarrySamples.clean, files: files, date: date)
        return try IndexCarrySamples.held(scanned)
    }

    /// The shapes package with `shapesFiles`, covered as `CarrySamples`
    /// covers it but from `grownBundles`.
    private func grown() throws -> ScannedSnapshot {
        let plain = try CarrySamples.scan(git: CarrySamples.clean, files: shapesFiles)
        let coverage = CoverageRows.normalized(try CoverageSamples.shapes(records: plain.report.records))
        return CoverageSnapshots.replacing(
            plain,
            git: plain.info.git,
            coverage: Self.rebundled(coverage, Self.grownBundles),
            run: CarrySamples.run
        )
    }

    /// The Coverage fixture sample's snapshot, scanned afresh.
    private func fixture() throws -> ScannedSnapshot {
        switch self {
        case .fixtureUnresolved:
            let plain = try MutationCarrySamples.scan(git: MutationCarrySamples.clean)
            let unresolved = MutationSnapshots.unresolving(
                MutationCarrySamples.counterPath,
                in: try MutationCarrySamples.results()
            )
            return MutationSnapshots.replacing(
                plain,
                git: plain.info.git,
                mutation: unresolved,
                run: MutationCarrySamples.run
            )

        case .fixtureWithoutNeverCalled:
            let files = MutationCarrySamples.withoutNeverCalled
            let scanned = try MutationCarrySamples.scan(git: MutationCarrySamples.clean, files: files)
            return try MutationCarrySamples.held(scanned)

        default:
            return try MutationCarrySamples.held(try MutationCarrySamples.scan(git: MutationCarrySamples.clean))
        }
    }

    /// The `IndexCarrySamples` sample's snapshot, scanned afresh.
    private func indexCarry() throws -> ScannedSnapshot {
        let renamed = [Self.indexCarryRenamed, .indexCarryRenamedIdentified].contains(self)
        let scanned = try Self.indexCarry(renamed ? [IndexCarrySamples.libPath: Self.renamedLibrary] : [:])
        return [Self.indexCarryIdentified, .indexCarryRenamedIdentified].contains(self)
            ? Self.identified(scanned)
            : scanned
    }

    /// The sample's snapshot, scanned afresh.
    func snapshot() throws -> ScannedSnapshot {
        switch self {
        case .libraryT1:
            try IndexStoreSamples.snapshot(commit: StoreSampleBase.commit)

        case .everyBlock:
            try StoreSampleBase.make().snapshot(for: StoreRoundTripPBT.wholeCase(reversed: false))

        case .shapesCoverage, .shapesReflowed, .shapesWithoutHelper:
            try CarrySamples.covered(try CarrySamples.scan(git: CarrySamples.clean, files: shapesFiles))

        case .shapesGrown:
            try grown()

        case .sharedAccessorKey:
            try CarrySamples.scan(
                git: CarrySamples.clean,
                files: Self.splitAccessors,
                targets: Self.splitTargets,
                date: SnapshotHarness.date
            )

        case .fixtureMutation, .fixtureUnresolved, .fixtureWithoutNeverCalled:
            try fixture()

        case .indexCarry, .indexCarryIdentified, .indexCarryRenamed, .indexCarryRenamedIdentified:
            try indexCarry()
        }
    }
}
