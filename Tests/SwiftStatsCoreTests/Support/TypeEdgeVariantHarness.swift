//
//  TypeEdgeVariantHarness.swift
//  SwiftStatsCoreTests
//
//  A recorded fixture read again and again with its recording edited, for
//  `TypeEdgeMaskPBT` (M7b, design §9.4): the measured copy, the recording
//  with the copy's paths put back, the unit filter and the scan's facts
//  are made once (as `CouplingHarness` makes them); each run walks an
//  edited recording, joins it to the copy's records and makes the
//  reference graph's input and the coupling from that. Nothing is built
//  or run.
//

import Foundation
@testable import SwiftStatsCore

/// A recorded fixture's coupling, for edited copies of its recording.
struct TypeEdgeVariantHarness {
    /// One edited recording's coupling.
    struct Run {
        /// What the reference graph read.
        let input: ReferenceGraph.Input
        /// The coupling as the `index` block writes it.
        let coupling: IndexCoupling
    }

    /// The measured copy.
    let fixture: BuildFixture
    /// The recording, the copy's paths put back.
    let source: RecordedIndexSource
    /// The unit filter.
    let filter: UnitFilter
    /// What the read has of the scan.
    let scan: IndexAdapter.Scan
    /// The files references and types are read from: every measured one.
    let joinable: Set<String>

    /// The harness over `recorded`'s recording.
    init(_ recorded: RecordedFixture) throws {
        let copy = try BuildFixture(recorded)
        do {
            let package = try JSONDecoder().decode(DescribedPackage.self, from: recorded.data("describe.json"))
            source = try RecordedIndexSource(
                recording: recorded.data("reader.json"),
                restoring: IndexFixtureScan.restoring(copy)
            )
            filter = try UnitFilter(root: copy.root, scratch: copy.build, package: package)
            let measured = copy.measured
            joinable = Set(measured.files.map(\.path))
            scan = IndexAdapter.Scan(
                root: copy.package.root,
                records: measured.records,
                types: measured.types,
                files: measured.files,
                targets: copy.targets,
                topLevelLines: measured.topLevelLines,
                fileScopedTypes: measured.fileScopedTypes,
                warnings: measured.warnings,
                parsed: PackageScanner.parsedByPath(measured.parsed)
            )
            fixture = copy
        } catch {
            copy.remove()
            throw error
        }
    }

    /// The coupling of `edited`, a copy of `source`.
    func run(_ edited: RecordedIndexSource) throws -> Run {
        let walked = try IndexWalk.walk(edited, filter: filter)
        let join = USRJoin(snapshot: walked, records: scan.records, files: joinable, changedFiles: [])
        return Run(
            input: IndexCoupling.input(snapshot: walked, join: join, scan: scan, joinable: joinable),
            coupling: IndexCoupling(
                snapshot: walked,
                join: join,
                scan: scan,
                joinable: joinable,
                packageTargets: Set(filter.modules.values)
            )
        )
    }

    /// Removes the copy.
    func remove() {
        fixture.remove()
    }
}
