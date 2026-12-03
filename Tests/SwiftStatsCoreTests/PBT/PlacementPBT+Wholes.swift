//
//  PlacementPBT+Wholes.swift
//  SwiftStatsCoreTests
//
//  P6.2's wholes check: each copy `CloneMapper` maps lists as `wholes` the
//  records its range covers whole, nested ones included, in source order,
//  by start, then key (`CloneInstance.wholes`, `PackageScanner.recordOrder`),
//  worked out apart from `recordOrder`. The metamorphic order law can't see
//  a wrong total order, since every listing gives the same wrong copies;
//  this postcondition can. Its planted defect, the wholes listed by key
//  alone (a file's records sorted without their start, PackageScanner
//  56:46), and the meta-test that feeds it to the check; its example of a
//  parent and its child is in `PlacementExampleTests+Copies.swift`.
//

@testable import SwiftStatsCore
import Testing

/// P6.2's wholes check and its planted defect.
extension PlacementPBT {
    /// The keys of `input`'s records of `file` that `range` covers whole,
    /// nested ones included, by start (line, then column), then key:
    /// source order, worked out apart from `PackageScanner.recordOrder`.
    static func coveredKeys(_ input: PlacementCase, file: String, range: SourceSpan) -> [String] {
        input.records
            .filter { $0.file == file && range.contains($0.range) }
            .sorted { lhs, rhs in
                (lhs.range.start.line, lhs.range.start.column, lhs.key)
                    < (rhs.range.start.line, rhs.range.start.column, rhs.key)
            }
            .map(\.key)
    }

    /// Whether each of `copies`, mapped over `input`'s records, lists as
    /// `wholes` the keys of the records of its file its range covers whole,
    /// nested ones included, in source order: by start, then key, as
    /// `CloneInstance.wholes` ("in source order") and
    /// `PackageScanner.recordOrder` ("by file, then start position, then
    /// key") say. Records an issue for each breach, the first few by name.
    static func checkWholes(_ input: PlacementCase, copies: [CloneInstance]) -> Bool {
        let breaches = copies.compactMap { copy -> String? in
            let covered = coveredKeys(input, file: copy.file, range: copy.range)
            guard copy.wholes != covered else {
                return nil
            }
            return "maps the copy at \(copy.file) \(PlacementCase.text(of: copy.range)) with the wholes "
                + "\(copy.wholes), not the records it covers by start, then key, \(covered)"
        }
        return report(breaches, subject: "listing a copy's whole records")
    }

    /// `copies` with each one's `wholes` sorted by key alone: what a clone
    /// mapper whose records are sorted without their start lists
    /// (PackageScanner 56:46), a planted defect.
    static func keyOrderedWholes(_ copies: [CloneInstance]) -> [CloneInstance] {
        copies.map { copy in
            CloneInstance(
                file: copy.file,
                range: copy.range,
                strippedLines: copy.strippedLines,
                containing: copy.containing,
                wholes: copy.wholes.sorted()
            )
        }
    }

    @Test("""
        P6.2's wholes check detects a planted defect: a copy's wholes listed by key alone, a child before its parent
        """)
    func wholesCheckDetectsKeyOrder() {
        let input = Self.testCase
        let mapping = CloneMapper(records: input.records, parsed: []).mapping(of: Self.cloneRun(of: input))
        let copies = Self.copies(of: mapping)

        PlantedDefect.expectDetected("the wholes listed by key alone", sourceLocation: #_sourceLocation) {
            Self.checkWholes(input, copies: Self.keyOrderedWholes(copies))
        }
    }
}
