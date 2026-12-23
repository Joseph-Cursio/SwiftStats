//
//  CoverageAttachment+Plain.swift
//  SwiftStatsCoreTests
//
//  Coverage of handwritten files, for tests that aren't about crash
//  markers, lazy getters or generated files.
//

@testable import SwiftStatsCore

extension CoverageFileLines {
    /// The lines of a file that isn't generated and has no crash marker on
    /// a partly run line.
    init(file: String, lines: [CoverageLineRun], skipped: [CoverageLineRange]) {
        self.init(file: file, lines: lines, skipped: skipped, markers: [], generated: false)
    }
}

extension CoverageAttachment {
    /// What is attached to a type or file that isn't generated and has no
    /// lazy getter.
    init(owner: String, attachedTo: FindingTarget, lines: CoverageTally, regions: CoverageTally) {
        self.init(
            owner: owner,
            attachedTo: attachedTo,
            lines: lines,
            regions: regions,
            onUse: CoverageTally(covered: 0, total: 0),
            generated: false
        )
    }
}
