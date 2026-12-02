//
//  IndexCarryPBT+TypeStatusDefects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M2's index carry checks (design D15) that the
//  SwiftMutator run's gaps added, each written as a function of the
//  subject's own refusals and carries: of two types of one file gone, the
//  one declared first named rather than the least by name; and a carried
//  collector's status left as the rescan's own rather than the carried
//  run's.
//

@testable import SwiftStatsCore
import Testing

extension IndexCarryPBT {
    @Test("""
        M2's index refusal check detects a planted defect: of two types of one file gone, the one declared first \
        named, not the least by name
        """)
    func refusalCheckDetectsTypesByPlace() throws {
        let base = try Self.cleanBase()
        let input = IndexCarryCase(tree: .clean, perturbations: [.typeRefiled, .typeGoneLater, .familyKept])
        let perturbed = base.applying(input.perturbations)
        let beta = try #require(base.scan.report.types.first { $0.name == "Beta" })
        let report = perturbed.scan.report
        let types = report.types + [beta]
        let planted = Self.refusal(of: perturbed, records: report.records, types: types, files: report.files)

        #expect(planted?.contains("`Hidden`") == true)
        PlantedDefect.expectDetected("the type declared first named", sourceLocation: #_sourceLocation) {
            Self.checkRefusal(input, base: base, reason: planted, snapshotReason: planted)
        }
    }

    @Test("M2's index carry check detects a planted defect: periphery's status left as the rescan's own")
    func carryCheckDetectsOwnStatusKept() throws {
        let base = try Self.cleanBase()
        let carry = Self.carry(of: base.applying([.metricsChanged]))
        let own = try #require(carry.perturbed.scan.report.collectors.first { $0.name == PeripheryAdapter.name })
        let report = carry.carried.report.with(deadCode: carry.perturbed.held.deadCode, status: own)
        let planted = Carry(
            perturbed: carry.perturbed,
            reason: carry.reason,
            carried: ScannedSnapshot(info: carry.carried.info, report: report),
            reheld: carry.reheld,
            reheldReason: carry.reheldReason,
            recarried: carry.recarried
        )

        #expect(report.collectors != carry.carried.report.collectors)
        PlantedDefect.expectDetected("the rescan's own status kept", sourceLocation: #_sourceLocation) {
            Self.checkCarry(planted)
        }
    }
}
