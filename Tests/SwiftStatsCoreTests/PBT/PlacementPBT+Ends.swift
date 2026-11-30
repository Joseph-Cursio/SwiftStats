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
//  for a position going to a type, one and two columns past the type's
//  last character and on the line after it, the last two past it; for one
//  going to its file, on the next line; then one column after the
//  position. A span going to a type or its file keeps that place whatever
//  its end. An end at column 1 is left out and pinned as current behaviour
//  (design B21). Its check, the property, its examples and B21's pinned
//  example; the planted defects and their meta-tests are in
//  `PlacementPBT+EndDefects.swift`.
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
    /// What it counts when an end lies past the type its span goes to.
    static let typePastEnd = "an end past the type its span goes to"
    /// The classes P6.3 requires to fire at least once.
    static let endAntecedents = [pastEnd, withinEnd, laterLineEnd, earlierLineEnd, typePastEnd]

    /// The record of `input` keyed `key` in `point`'s file, if any.
    static func record(_ key: String, at point: PlacementCase.Point, in input: PlacementCase) -> FunctionRecord? {
        input.record(keyed: key, in: point.file)
    }

    /// The type of `input` holding `point` that `text` names, as a type
    /// place names it, if any.
    static func heldType(_ text: String, at point: PlacementCase.Point, in input: PlacementCase) -> TypeRecord? {
        input.typesHolding(point).first { owner(of: $0) == text }
    }

    /// The ends `point` is tried with, given `free`, where it goes with no
    /// end, as the header says; only those whose column is above 1.
    static func ends(
        for point: PlacementCase.Point,
        free: PositionPlacement.Place,
        in input: PlacementCase
    ) -> [SourcePosition] {
        let position = point.position
        let after = SourcePosition(line: position.line, column: position.column + 1)
        let ends: [SourcePosition]
        switch free {
        case .record(let key):
            guard let last = record(key, at: point, in: input)?.range.end else {
                return [after]
            }
            let earlier = SourcePosition(
                line: last.line - 1,
                column: max(last.column, position.column) + secondEndColumns
            )
            ends = [
                SourcePosition(line: last.line, column: last.column + 1),
                SourcePosition(line: last.line, column: last.column + secondEndColumns),
                SourcePosition(line: last.line + 1, column: secondEndColumns),
                SourcePosition(line: last.line + secondEndColumns, column: last.column + 1)
            ] + (earlier.line >= position.line ? [earlier] : []) + [after]

        case .type(let text):
            guard let last = heldType(text, at: point, in: input)?.range.end else {
                return [after]
            }
            ends = [
                SourcePosition(line: last.line, column: last.column + 1),
                SourcePosition(line: last.line, column: last.column + secondEndColumns),
                SourcePosition(line: last.line + 1, column: secondEndColumns),
                after
            ]

        case .file:
            ends = [SourcePosition(line: position.line + 1, column: secondEndColumns), after]

        case .unmapped:
            ends = [after]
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
    /// one within it on an earlier line at a column past its last
    /// character, and one past the type its span goes to.
    static func endLabels(of placed: [EndPlace], in input: PlacementCase) -> [String] {
        let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
        var labels: Set<String> = []
        for span in placed {
            if case .type(let text) = span.free, let last = heldType(text, at: span.point, in: input)?.range.end,
               SourcePosition(line: span.end.line, column: span.end.column - 1) > last {
                labels.insert(typePastEnd)
            }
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

    // MARK: P6.3

    /// Invariant: given an end whose column is above 1, a span is
    /// unmapped exactly when the position before its end lies past the end
    /// of the record its position goes to; otherwise, a span going to a
    /// type or its file included, it goes where its position goes.
    /// Why it holds: `place(at:end:in:)`'s doc comment and
    /// `PositionPlacement`'s header ("given an end, a span ending past its
    /// record is unmapped"); PRD §7.8 ("one whose first region runs past
    /// its record").
    /// Why it might not: an end at column 1 makes the position before it
    /// column 0, past a record ending on the line before (design B21,
    /// pinned in `columnOneEndPinned`), so such ends are left out; the
    /// ends tried are derived from where the position goes, not drawn: on
    /// its record's last line, on the two lines after it and on the line
    /// before it; on its type's last line and the line after it; on the
    /// line after a position its file holds (line 0 always is); and one
    /// column after the position.
    /// Oracle: postconditions relative to the place with no end; planted
    /// defects: `<=` made `<`, the `- 1` dropped, an end on another line
    /// than the record's last kept on it, each detected in 20 of 20 runs
    /// (step 22), and a span ending past its type unmapped, in 20 of 20
    /// (review); the end compared as it is, an end on another line kept,
    /// and a span ending past its type unmapped (meta-tests).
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

    @Test("a span going to a type, or to its file, keeps that place with an end past the type or on a later line")
    func endsPastTypeKeep() {
        let input = Self.testCase
        let placement = PositionPlacement(
            records: input.records,
            types: input.types,
            topLevelLines: input.topLevelLines,
            fileScopedTypes: [:],
            roles: .production
        )
        let placed = input.points.flatMap { point in
            let free = placement.place(at: point.position, end: nil, in: point.file)
            return Self.ends(for: point, free: free, in: input).map { end in
                EndPlace(
                    point: point,
                    roles: .production,
                    free: free,
                    end: end,
                    placed: placement.place(at: point.position, end: end, in: point.file)
                )
            }
        }

        #expect(Self.checkEnds(input, placed: placed))
        let spans = { (text: String) in placed.filter { $0.point.testDescription == text } }
        #expect(spans("Sources/Lib/Shelf.swift:2:1").map(\.end) == [
            SourcePosition(line: 15, column: 2),
            SourcePosition(line: 15, column: 3),
            SourcePosition(line: 16, column: 2),
            SourcePosition(line: 2, column: 2)
        ])
        #expect(spans("Sources/Lib/Shelf.swift:2:1").allSatisfy { $0.placed == .type("Lib::Box0") })
        #expect(spans("Sources/Lib/Shelf.swift:0:1").map(\.end) == [
            SourcePosition(line: 1, column: 2),
            SourcePosition(line: 0, column: 2)
        ])
        #expect(spans("Sources/Lib/Shelf.swift:0:1").allSatisfy { $0.placed == .file })
        #expect(Self.endLabels(of: placed, in: input).contains(Self.typePastEnd))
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
}
