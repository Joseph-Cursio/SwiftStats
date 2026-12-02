//
//  CoverageCarryBase+Records.swift
//  SwiftStatsCoreTests
//
//  The edits of coverage the coverage carry model and its planted defects
//  make (design §5.1): coverage with other records, and a snapshot given
//  coverage as a scan attaches it. The record, type and report edits all
//  three carries make are `CarryRecords`'.
//

@testable import SwiftStatsCore

extension CoverageCarryBase {
    /// `report` with `records` for its records' coverage, the rest kept.
    static func coverage(_ report: CoverageReport, records: [CoverageRecord]) -> CoverageReport {
        CoverageReport(
            records: records,
            attachments: report.attachments,
            unmapped: report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )
    }

    /// `snapshot` with `coverage` attached as a scan attaches it, under the
    /// coverage status its report lists, with no warning added.
    static func withCoverage(_ coverage: CoverageReport, in snapshot: ScannedSnapshot) -> ScannedSnapshot {
        let status = snapshot.report.collectors.first { $0.name == CoverageAdapter.name }
            ?? CollectorStatus(name: CoverageAdapter.name, state: .ran, version: nil, reason: nil, options: [])
        let report = snapshot.report.with(coverage: coverage, status: status, warnings: [])
        return ScannedSnapshot(info: snapshot.info, report: report)
    }
}
