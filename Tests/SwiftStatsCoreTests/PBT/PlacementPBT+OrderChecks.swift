//
//  PlacementPBT+OrderChecks.swift
//  SwiftStatsCoreTests
//
//  P6.2's check, that two listings of a placement case gave the same
//  places, attachments and copies, and its planted defect: a finding
//  mapper that takes the first listed of the innermost records
//  (`FindingMapper` before B26's fix).
//

@testable import SwiftStatsCore
import Testing

/// P6.2's check and planted defect.
extension PlacementPBT {
    /// The first index at which `first` and `second` differ, and the text
    /// `<second's element>, not <first's>`; nil when they are equal.
    static func firstDifference<Element: Equatable>(
        _ first: [Element],
        _ second: [Element]
    ) -> (index: Int, text: String)? {
        guard first != second else {
            return nil
        }
        let index = zip(first, second).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? min(first.count, second.count)
        let describe = { (elements: [Element]) in index < elements.count ? "\(elements[index])" : "nothing" }
        return (index, "\(describe(second)), not \(describe(first))")
    }

    /// Whether `reordered`, what the subjects gave on `order`'s listing,
    /// is `listed`, what they gave on its case's own: the same places, the
    /// same attachments and the same copies, element by element. Records
    /// an issue for each subject that differs, at its first difference.
    static func checkOrder(_ order: PlacementOrder, listed: Listing, reordered: Listing) -> Bool {
        let input = order.input
        let names = placeNames(of: input)
        let points = input.points.map(\.testDescription)
        let name = { (names: [String], index: Int) in index < names.count ? names[index] : "past the end" }
        let breaches = [
            firstDifference(listed.places, reordered.places).map { "places \(name(names, $0.index)) on \($0.text)" },
            firstDifference(listed.locations, reordered.locations).map { difference in
                "attaches a finding at \(name(points, difference.index)) as \(difference.text)"
            },
            firstDifference(listed.copies, reordered.copies).map { "maps a copy as \($0.text)" }
        ]
        return report(breaches.compactMap(\.self), subject: "listing the records and types in another order")
    }

    /// The attachments a finding mapper that takes the first listed of
    /// the innermost records gives at `input`'s points, records listed as
    /// `records`: `FindingMapper` before B26's fix, a planted defect. Its
    /// types and files are left out (each point goes to its record or
    /// nowhere).
    static func firstListedLocations(_ input: PlacementCase, records: [FunctionRecord]) -> [FindingLocation] {
        input.points.map { point in
            let line = point.position.line
            let statements = input.topLevelLines[point.file] ?? []
            let holding = records.filter { record in
                record.file == point.file && record.range.start.line <= line && line <= record.range.end.line
                    && (record.kind != .topLevelCode || statements.contains(line))
            }
            let innermost = holding.min { lhs, rhs in
                lhs.range.start != rhs.range.start ? lhs.range.start > rhs.range.start : lhs.range.end < rhs.range.end
            }
            return FindingLocation(
                file: point.file,
                line: line,
                column: point.position.column,
                attachedTo: innermost == nil ? .file : .function,
                owner: innermost?.key
            )
        }
    }
}
