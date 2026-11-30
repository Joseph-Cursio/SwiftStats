//
//  PlacementPBT+Ends.swift
//  SwiftStatsCoreTests
//
//  P6.3: given an end whose column is above 1, `place(at:end:in:)` leaves
//  a span unmapped (`PositionPlacement.pastRecord`) exactly when the
//  position before the end lies past the end of the record the position
//  goes to, and otherwise places it as with no end. The ends tried are
//  derived from where the position goes: one and two columns past its
//  record's last character; on the line after its last line, and on the
//  line after that one column past its last character, both past it; on
//  the line before its last, a column past both its last character and
//  the position, within it (when that line isn't above the position's);
//  then one column after the position; elsewhere only the last. An end at
//  column 1 is left out and pinned as current behaviour (design B21). Its
//  check, the property, its examples, B21's pinned example, and two
//  meta-tests that feed a planted defect's places (the end compared as it
//  is; an end on another line kept) to the check.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P6.3: a span ending past its record is unmapped.
extension PlacementPBT {
    /// One placement of a span: where its position goes with no end, and
    /// with `end`.
    struct EndPlace: CustomTestStringConvertible {
        /// The span's position.
        let point: PlacementCase.Point
        /// The roles placed on.
        let roles: PositionPlacement.Roles
        /// Where the position goes with no end.
        let free: PositionPlacement.Place
        /// The span's end.
        let end: SourcePosition
        /// Where the span goes with that end.
        let placed: PositionPlacement.Place

        /// The position, end, roles and both places.
        var testDescription: String {
            "\(point.testDescription) ending \(end.line):\(end.column) (\(PlacementPBT.name(of: roles))): "
                + "\(free) with no end, \(placed) with it"
        }
    }

    /// The columns past a record's last character the second end tried
    /// lies at: one past the first, which keeps the span on the record.
    static let secondEndColumns = 2
    /// What P6.3's tally counts when an end lies past its record.
    static let pastEnd = "an end past its record"
    /// What it counts when an end lies within its record.
    static let withinEnd = "an end within its record"
    /// What it counts when an end lies past its record on a later line
    /// than the record's last.
    static let laterLineEnd = "an end on a later line past its record"
    /// What it counts when an end lies within its record on an earlier
    /// line than the record's last, at a column past the record's last
    /// character.
    static let earlierLineEnd = "an end on an earlier line within its record"
    /// The classes P6.3 requires to fire at least once.
    static let endAntecedents = [pastEnd, withinEnd, laterLineEnd, earlierLineEnd]

    /// The record of `input` keyed `key` in `point`'s file, if any.
    static func record(_ key: String, at point: PlacementCase.Point, in input: PlacementCase) -> FunctionRecord? {
        input.record(keyed: key, in: point.file)
    }

    /// The ends `point` is tried with, given `free`, where it goes with no
    /// end, as the header says; only those whose column is above 1.
    static func ends(
        for point: PlacementCase.Point,
        free: PositionPlacement.Place,
        in input: PlacementCase
    ) -> [SourcePosition] {
        let position = point.position
        var ends = [SourcePosition(line: position.line, column: position.column + 1)]
        if case .record(let key) = free, let last = record(key, at: point, in: input)?.range.end {
            let earlier = SourcePosition(
                line: last.line - 1,
                column: max(last.column, position.column) + secondEndColumns
            )
            ends = [
                SourcePosition(line: last.line, column: last.column + 1),
                SourcePosition(line: last.line, column: last.column + secondEndColumns),
                SourcePosition(line: last.line + 1, column: secondEndColumns),
                SourcePosition(line: last.line + secondEndColumns, column: last.column + 1)
            ] + (earlier.line >= position.line ? [earlier] : []) + ends
        }
        return ends.filter { $0.column > 1 }
    }

    /// Where a span of `point` ending at `end` goes by P6.3, given `free`,
    /// where its position goes with no end: unmapped when the position
    /// before `end` lies past its record's end, else as with no end.
    static func expected(
        _ free: PositionPlacement.Place,
        at point: PlacementCase.Point,
        end: SourcePosition,
        in input: PlacementCase
    ) -> PositionPlacement.Place {
        guard case .record(let key) = free, let range = record(key, at: point, in: input)?.range else {
            return free
        }
        let before = SourcePosition(line: end.line, column: end.column - 1)
        return before > range.end ? .unmapped(PositionPlacement.pastRecord) : free
    }

    /// The classes `placed` shows, for P6.3's tally: an end past its
    /// record, one within it, one past it on a later line than its last,
    /// and one within it on an earlier line at a column past its last
    /// character.
    static func endLabels(of placed: [EndPlace], in input: PlacementCase) -> [String] {
        let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
        var labels: Set<String> = []
        for span in placed {
            guard case .record(let key) = span.free, let last = record(key, at: span.point, in: input)?.range.end else {
                continue
            }
            if expected(span.free, at: span.point, end: span.end, in: input) == past {
                labels.insert(pastEnd)
                if span.end.line > last.line {
                    labels.insert(laterLineEnd)
                }
            } else {
                labels.insert(withinEnd)
                if span.end.line < last.line, span.end.column > last.column {
                    labels.insert(earlierLineEnd)
                }
            }
        }
        return endAntecedents.filter(labels.contains)
    }

    /// Whether each of `placed`, spans of `input`'s points with ends whose
    /// column is above 1, went where P6.3 says: unmapped exactly when the
    /// position before its end lies past its record's end, else as with
    /// no end. Records an issue for each breach, the first few by name.
    static func checkEnds(_ input: PlacementCase, placed: [EndPlace]) -> Bool {
        let breaches = placed.compactMap { span -> String? in
            guard span.end.column > 1 else {
                return "is tried with an end at column 1: \(span.testDescription)"
            }
            let wanted = expected(span.free, at: span.point, end: span.end, in: input)
            return span.placed == wanted ? nil : "places \(span.testDescription), not \(wanted)"
        }
        return report(breaches, subject: "placing spans with an end")
    }

    /// `placed` as a placement that compares the end itself with its
    /// record's end, not the position before it, would place each span:
    /// a planted defect.
    static func endCompared(_ placed: [EndPlace], in input: PlacementCase) -> [EndPlace] {
        placed.map { span in
            guard case .record(let key) = span.free, let range = record(key, at: span.point, in: input)?.range else {
                return span
            }
            let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
            let place = span.end > range.end ? past : span.free
            return EndPlace(point: span.point, roles: span.roles, free: span.free, end: span.end, placed: place)
        }
    }

    /// `placed` as a placement that keeps a span ending on another line
    /// than its record's last on the record, comparing columns only on
    /// that line, would place each span: a planted defect.
    static func otherLineKept(_ placed: [EndPlace], in input: PlacementCase) -> [EndPlace] {
        placed.map { span in
            guard case .record(let key) = span.free, let range = record(key, at: span.point, in: input)?.range else {
                return span
            }
            let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
            let within = span.end.line != range.end.line || span.end.column - 1 <= range.end.column
            return EndPlace(
                point: span.point,
                roles: span.roles,
                free: span.free,
                end: span.end,
                placed: within ? span.free : past
            )
        }
    }

    // MARK: P6.3

    /// Invariant: given an end whose column is above 1, a span is
    /// unmapped exactly when the position before its end lies past the end
    /// of the record its position goes to; otherwise it goes where its
    /// position goes.
    /// Why it holds: `place(at:end:in:)`'s doc comment and
    /// `PositionPlacement`'s header ("given an end, a span ending past its
    /// record is unmapped"); PRD §7.8 ("one whose first region runs past
    /// its record").
    /// Why it might not: an end at column 1 makes the position before it
    /// column 0, past a record ending on the line before (design B21,
    /// pinned in `columnOneEndPinned`), so such ends are left out; the
    /// ends tried are derived from the position's record, not drawn: on
    /// its last line, on the two lines after it and on the line before
    /// it, and one column after the position.
    /// Oracle: postconditions relative to the place with no end; planted
    /// defects: `<=` made `<`, the `- 1` dropped, an end on another line
    /// than the record's last kept on it, each detected in 20 of 20 runs
    /// (step 22); the end compared as it is, and an end on another line
    /// kept (meta-tests).
    /// Tier: Strict (stop-ship).
    @Test(
        """
        given an end whose column is above 1, a span is unmapped exactly when the position before its end lies past \
        its record's end
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func endsPastRecordUnmap() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.placeRuns), input: RecordGen.placements) { input in
            PBTTrace.note(input)
            let placed = Self.roles.flatMap { roles in
                let placement = PositionPlacement(
                    records: input.records,
                    types: input.types,
                    topLevelLines: input.topLevelLines,
                    fileScopedTypes: [:],
                    roles: roles
                )
                return input.points.flatMap { point in
                    let free = placement.place(at: point.position, end: nil, in: point.file)
                    return Self.ends(for: point, free: free, in: input).map { end in
                        let placed = placement.place(at: point.position, end: end, in: point.file)
                        return EndPlace(point: point, roles: roles, free: free, end: end, placed: placed)
                    }
                }
            }
            Self.endLabels(of: placed, in: input).forEach(tally.fire)
            if Self.checkEnds(input, placed: placed) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.endAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("""
        an end one column past a record's last character keeps the span on it; two columns past, or on a later line, \
        leaves it unmapped
        """)
    func endsAroundRecordEnd() {
        let input = Self.testCase
        let placed = Self.roles.flatMap { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.flatMap { point in
                let free = placement.place(at: point.position, end: nil, in: point.file)
                return Self.ends(for: point, free: free, in: input).map { end in
                    EndPlace(
                        point: point,
                        roles: roles,
                        free: free,
                        end: end,
                        placed: placement.place(at: point.position, end: end, in: point.file)
                    )
                }
            }
        }

        #expect(Self.checkEnds(input, placed: placed))
        let start = placed.filter { span in
            span.point.testDescription == "Sources/Lib/Shelf.swift:16:1" && span.roles == .production
        }
        #expect(start.map(\.end) == [
            SourcePosition(line: 16, column: 14),
            SourcePosition(line: 16, column: 15),
            SourcePosition(line: 17, column: 2),
            SourcePosition(line: 18, column: 14),
            SourcePosition(line: 16, column: 2)
        ])
        let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
        let kept = PositionPlacement.Place.record("Lib::func run() [4]")
        #expect(start.map(\.placed) == [kept, past, past, past, kept])
        #expect(Self.endLabels(of: placed, in: input) == Self.endAntecedents)
    }

    @Test("a span ending past a nested record but inside its parent is unmapped, not moved to the parent")
    func endPastChildUnmaps() {
        let placement = PositionPlacement(
            records: Self.testCase.records,
            types: Self.testCase.types,
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .every
        )
        let point = PlacementCase.Point(file: RecordGen.files[0], position: SourcePosition(line: 8, column: 9))
        let free = placement.place(at: point.position, end: nil, in: point.file)
        let ends = [SourcePosition(line: 8, column: 22), SourcePosition(line: 9, column: 2)]
        let placed = ends.map { end in
            EndPlace(
                point: point,
                roles: .every,
                free: free,
                end: end,
                placed: placement.place(at: point.position, end: end, in: point.file)
            )
        }

        #expect(Self.checkEnds(Self.testCase, placed: placed))
        #expect(free == .record("Lib::func put(_: Int) -> Int / func help(_: Int) / func deep() [3]"))
        #expect(placed.map(\.placed) == [free, .unmapped(PositionPlacement.pastRecord)])
    }

    @Test("""
        B21: an end at column 1 of the line after a record's last line leaves the span unmapped, and at column 1 of \
        its last line keeps it
        """)
    func columnOneEndPinned() {
        let range = SourceSpan(start: SourcePosition(line: 2, column: 1), end: SourcePosition(line: 6, column: 2))
        let record = PlacementCase.record(
            Self.testCase.records[4],
            key: "Lib::func run()",
            parentKey: nil,
            range: range,
            role: .production
        )
        let placement = PositionPlacement(
            records: [record],
            types: [],
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .every
        )
        let position = SourcePosition(line: 4, column: 1)

        let pastLine = placement.place(at: position, end: SourcePosition(line: 7, column: 1), in: RecordGen.files[0])
        let lastLine = placement.place(at: position, end: SourcePosition(line: 6, column: 1), in: RecordGen.files[0])

        // Current behaviour, kept until a producer writes column-1 ends: the
        // span's last character is the break ending line 6, which the
        // record, ending at 6:2, doesn't include; the position before the
        // end is 7:0, past 6:2, so the span is unmapped.
        #expect(pastLine == .unmapped(PositionPlacement.pastRecord))
        #expect(lastLine == .record("Lib::func run()"))
    }

    @Test("P6.3's check detects a planted defect: the end compared as it is, not the position before it")
    func endCheckDetectsComparedEnd() {
        let input = Self.testCase
        let placement = PositionPlacement(
            records: input.records,
            types: input.types,
            topLevelLines: input.topLevelLines,
            fileScopedTypes: [:],
            roles: .every
        )
        let placed = input.points.flatMap { point in
            let free = placement.place(at: point.position, end: nil, in: point.file)
            return Self.ends(for: point, free: free, in: input).map { end in
                EndPlace(point: point, roles: .every, free: free, end: end, placed: free)
            }
        }

        PlantedDefect.expectDetected("the end compared as it is", sourceLocation: #_sourceLocation) {
            Self.checkEnds(input, placed: Self.endCompared(placed, in: input))
        }
    }

    @Test("P6.3's check detects a planted defect: a span ending on another line than its record's last kept on it")
    func endCheckDetectsOtherLineKept() {
        let input = Self.testCase
        let placement = PositionPlacement(
            records: input.records,
            types: input.types,
            topLevelLines: input.topLevelLines,
            fileScopedTypes: [:],
            roles: .every
        )
        let placed = input.points.flatMap { point in
            let free = placement.place(at: point.position, end: nil, in: point.file)
            return Self.ends(for: point, free: free, in: input).map { end in
                EndPlace(point: point, roles: .every, free: free, end: end, placed: free)
            }
        }

        PlantedDefect.expectDetected("an end on another line kept", sourceLocation: #_sourceLocation) {
            Self.checkEnds(input, placed: Self.otherLineKept(placed, in: input))
        }
    }
}
