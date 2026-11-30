//
//  PlacementPBT+OrderChecks.swift
//  SwiftStatsCoreTests
//
//  P6.2's checks: that two listings of a placement case gave the same
//  places, attachments and copies, and that each finding's attachment and
//  each copy's `containing` record keep the innermost rule; and their
//  planted defects: a finding mapper that takes the first listed of the
//  innermost records (`FindingMapper` before B26's fix), one that takes
//  the longer of two records sharing a start, and the outermost holder
//  named as a copy's containing record.
//

@testable import SwiftStatsCore
import Testing

/// P6.2's checks and planted defects.
extension PlacementPBT {
    /// What naming `found` breaks of the innermost rule over `holders`,
    /// each a key and a range holding the same thing: when none holds it,
    /// naming one; else naming none, one not among them, or one another
    /// holder beats by a later start, then an earlier end, then a lesser
    /// key. Empty when it keeps the rule.
    static func innermostBreaches(found: String?, holders: [(key: String, range: SourceSpan)]) -> [String] {
        guard let found else {
            return holders.first.map { ["names nothing though \($0.key) holds it"] } ?? []
        }
        guard let range = holders.first(where: { $0.key == found })?.range else {
            return ["names \(found), which doesn't hold it"]
        }
        let later = holders.first { $0.range.start > range.start }
        let earlier = holders.first { $0.range.start == range.start && $0.range.end < range.end }
        let lesser = holders.first { $0.range == range && $0.key < found }
        return [
            later.map { "names \(found) though \($0.key) holds it and starts later" },
            earlier.map { "names \(found) though \($0.key) holds it, starts with it and ends first" },
            lesser.map { "names \(found), not the least key of its range, \($0.key)" }
        ]
        .compactMap(\.self)
    }

    /// Whether each of `locations`, the attachments of `input`'s points in
    /// order, goes where PRD §7.16 and `FindingMapper`'s header say: to the
    /// record whose lines hold the point's line (top-level code only on its
    /// statement lines), else the type whose lines hold it, else the
    /// point's file, each the one that starts last, then ends first, then
    /// has the least key or name. Records an issue for each breach, the
    /// first few by name.
    static func checkAttachments(_ input: PlacementCase, locations: [FindingLocation]) -> Bool {
        var breaches: [String] = []
        if locations.count != input.points.count {
            breaches.append("gives \(locations.count) attachments for \(input.points.count) points")
        }
        for (point, location) in zip(input.points, locations) {
            let line = point.position.line
            let statements = input.topLevelLines[point.file] ?? []
            let records = input.records
                .filter { record in
                    record.file == point.file && record.range.start.line <= line && line <= record.range.end.line
                        && (record.kind != .topLevelCode || statements.contains(line))
                }
                .map { (key: $0.key, range: $0.range) }
            let types = input.types
                .filter { $0.file == point.file && $0.range.start.line <= line && line <= $0.range.end.line }
                .map { (key: owner(of: $0), range: $0.range) }
            let target: FindingTarget = records.isEmpty ? (types.isEmpty ? .file : .type) : .function
            let found = [
                location.file == point.file && location.line == line && location.column == point.position.column
                    ? nil : "moves the place to \(location.file):\(String(describing: location.line))",
                location.attachedTo == target ? nil : "attaches to a \(location.attachedTo), not a \(target)"
            ]
            .compactMap(\.self) + innermostBreaches(found: location.owner, holders: records.isEmpty ? types : records)
            breaches += found.map { "attaches a finding at \(point.testDescription) and \($0)" }
        }
        return report(breaches, subject: "attaching findings")
    }

    /// The attachments a finding mapper that takes the longer of two
    /// records sharing a start gives at `input`'s points: `FindingMapper`'s
    /// end tie-break reversed, a planted defect. Its types and files are
    /// left out, as `firstListedLocations(_:records:)`'s are.
    static func longerFirstLocations(_ input: PlacementCase) -> [FindingLocation] {
        input.points.map { point in
            let line = point.position.line
            let statements = input.topLevelLines[point.file] ?? []
            let holding = input.records.filter { record in
                record.file == point.file && record.range.start.line <= line && line <= record.range.end.line
                    && (record.kind != .topLevelCode || statements.contains(line))
            }
            let innermost = holding.min { lhs, rhs in
                if lhs.range.start != rhs.range.start {
                    return lhs.range.start > rhs.range.start
                }
                return lhs.range.end != rhs.range.end ? lhs.range.end > rhs.range.end : lhs.key < rhs.key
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

    /// Whether `copies`, mapped over `input`'s records from `cloneRun(of:)`,
    /// are one copy at each of the case's record and type ranges (a run
    /// that gave no mapping gives none, so fails this), and each names as
    /// `containing` the record holding its range that starts last, then
    /// ends first, then has the least key, and none when no record holds
    /// it. Records an issue for each breach, the first few by name.
    static func checkContaining(_ input: PlacementCase, copies: [CloneInstance]) -> Bool {
        let spans = input.records.map { "\($0.file) \(PlacementCase.text(of: $0.range))" }
            + input.types.map { "\($0.file) \(PlacementCase.text(of: $0.range))" }
        let mapped = copies.map { "\($0.file) \(PlacementCase.text(of: $0.range))" }
        let missed = mapped.sorted() == spans.sorted() ? [] : [
            "maps \(copies.count) copies at \(mapped.sorted().prefix(shownBreaches)), not one at each of the "
                + "\(spans.count) record and type ranges \(spans.sorted().prefix(shownBreaches))"
        ]
        let breaches = missed + copies.flatMap { copy in
            let holders = input.records
                .filter { $0.file == copy.file && $0.range.contains(copy.range) }
                .map { (key: $0.key, range: $0.range) }
            return innermostBreaches(found: copy.containing, holders: holders).map { breach in
                "maps the copy at \(copy.file) \(PlacementCase.text(of: copy.range)) and \(breach)"
            }
        }
        return report(breaches, subject: "naming a copy's containing record")
    }

    /// `copies` with each `containing` record replaced by the record of
    /// `input` holding it that starts first: the outermost holder, a
    /// planted defect.
    static func outermostContaining(_ copies: [CloneInstance], in input: PlacementCase) -> [CloneInstance] {
        copies.map { copy in
            let outermost = input.records
                .filter { $0.file == copy.file && $0.range.contains(copy.range) }
                .min { $0.range.start < $1.range.start }
            return CloneInstance(
                file: copy.file,
                range: copy.range,
                strippedLines: copy.strippedLines,
                containing: outermost?.key,
                wholes: copy.wholes
            )
        }
    }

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
