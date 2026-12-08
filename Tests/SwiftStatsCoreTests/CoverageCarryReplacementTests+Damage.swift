import Foundation
@testable import SwiftStatsCore
import Testing

/// What a rescan does to held coverage whose report's bytes are damaged
/// (M5, design §6; PRD §7.8): bytes that aren't raw DEFLATE, or a stream
/// at its own length that isn't the report's JSON, read as coverage too
/// damaged to read, which stops the rescan, and `--drop-coverage`
/// replaces it without coverage.
extension CoverageCarryReplacementTests {
    @Test(
        "a held report that doesn't inflate, or doesn't decode, stops a rescan as damaged coverage",
        arguments: ReportDamage.allCases
    )
    func damagedHeldReport(damage: ReportDamage) throws {
        let (package, workspace) = try CarrySamples.store()
        defer { package.remove() }
        let covered = try CarrySamples.covered(try CarrySamples.scan(git: CarrySamples.clean))
        let held = try workspace.save(covered, drop: [])
        try damage.apply(id: held.id, in: workspace.store.url)
        let rescan = try CarrySamples.scan(git: CarrySamples.clean, date: SnapshotHarness.date + CarrySamples.day)

        #expect(throws: StoreError.damagedCoverage(snapshot: "Probe at c1", reason: damage.reason(id: held.id))) {
            try workspace.save(rescan, drop: [])
        }
        let dropped = try workspace.save(rescan, drop: .coverage)

        #expect(dropped.snapshot == rescan)
        #expect(try workspace.store.load(id: dropped.id).coverage == nil)
    }
}
