//
//  CrossCheckTests+Stored.swift
//  SwiftStatsCoreTests
//
//  A fresh cross-check against a stored and a carried one (M7b, design
//  §6.1, §6.8, §9.2 "fresh against stored", T10).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Fresh against stored (M7b design §6.1, §6.8, T10): the Coupling
/// fixture's fresh T1 report writes the same JSON as `report`'s reprint
/// from the store, the cross-check recomputed from the reprint's facts is
/// the fresh one, and a T0 scan carrying the stored index results gets
/// the fresh scan's cross-check, since every scan computes it in
/// `ScanReport.with(index:status:)`.
extension CrossCheckTests {
    @Test("a fresh T1 report equals its reprint from the store, and a carried scan's cross-check the fresh one's")
    func freshAgainstStored() async throws {
        let made = try TemporaryStore("CrossCheck")
        defer { made.remove() }
        var fresh: ScanReport?
        var saved: Int64?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            fresh = outcome.report
            saved = try made.store.save(outcome.snapshot)
        }
        let report = try #require(fresh)
        let id = try #require(saved)
        let block = try #require(report.syntaxCoupling?.crossCheck)
        let reprint = try made.store.report(id: id)

        #expect(try ScanReportEncoder.encode(reprint) == ScanReportEncoder.encode(report))
        #expect(CrossCheck.make(CrossCheckFacts(report: reprint)) == block)
        #expect(block.items.count == 73)

        let held = try #require(try made.store.heldIndex(id: id))
        var carried: CrossCheckReport?
        var plain: CrossCheckReport?
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            plain = outcome.report.syntaxCoupling?.crossCheck
            carried = IndexCarry.carried(held, onto: outcome.snapshot).report.syntaxCoupling?.crossCheck
        }
        #expect(plain?.notCompared?.reason == .needsIndex)
        #expect(try #require(carried) == block)
    }
}
