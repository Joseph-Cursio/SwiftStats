//
//  IndexCarryPBT+TypeStatusDefects.swift
//  SwiftStatsCoreTests
//
//  A planted defect for M2's index carry checks (design D15) that the
//  SwiftMutator run's gaps added, written as a function of the subject's
//  own refusals: of two types of one file gone, the one declared first
//  named rather than the least by name.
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
}
