//
//  CoverageLinker.swift
//  SwiftStatsCore
//
//  Links each public function to its tests (M5, PRD §7.8): by the coverage
//  build's index (`CoverageIndexLinks`), or by the names the tests write
//  (`CoverageTestLinks`) when it wasn't read or has no symbol for the
//  function.
//

import Foundation

/// Links production functions to the tests that call or read them.
struct CoverageLinker {
    /// Links them by names, and gives each one's link kind.
    private let names: CoverageTestLinks
    /// Links them by the coverage build's index; nil when it wasn't read.
    private let index: CoverageIndexLinks?

    /// The links of the tests of `measured`, the package at `root` with
    /// `targets`, by `index`, what the coverage build's index store holds,
    /// or by names when it is nil. `containers` are the keys of the
    /// subscripts whose accessors are records, and the tests
    /// `skipPatterns` (the run's `--skip` regexes) match are left out.
    init(
        measured: ScanMeasurements,
        targets: [TargetSummary],
        root: URL,
        containers: Set<String>,
        skipPatterns: [String],
        index: IndexSnapshot?
    ) {
        names = CoverageTestLinks(measured: measured, containers: containers, skipPatterns: skipPatterns)
        self.index = index.map { snapshot in
            CoverageIndexLinks(
                snapshot: snapshot,
                measured: measured,
                targets: targets,
                root: root,
                skipPatterns: skipPatterns
            )
        }
    }

    /// How `record` is linked; nil when it isn't a public function.
    func link(of record: FunctionRecord) -> CoverageLink? {
        names.link(of: record)
    }

    /// `record`'s USRs in the coverage build's index; none when it wasn't
    /// read or has no symbol for it.
    func symbols(of record: FunctionRecord) -> [SpelledName] {
        index?.symbols[record.key] ?? []
    }

    /// The tests of `targets`, the test targets that ran `record`, linked
    /// to it, whose link is `link`; nil for a witness.
    func linkedTests(of record: FunctionRecord, link: CoverageLink, targets: [String]) -> CoverageTestCount? {
        if link != .witness, let counted = index?.linkedTests(of: record, targets: targets) {
            return counted
        }
        return names.linkedTests(of: record, link: link, targets: targets)
            .map { CoverageTestCount(all: $0, direct: nil) }
    }
}
