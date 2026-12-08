//
//  PlacementPBT+Drift.swift
//  SwiftStatsCoreTests
//
//  P6.4: `USRJoin.innermost(of:holding:)`, the index join's copy of the
//  innermost rule, and `PositionPlacement` placing on every role agree on
//  the records that aren't top-level code: the join's record is the place's
//  record, and where the join finds none the place is no record, the
//  records listed in a drawn order (P6.2's input). A drift guard between
//  two implementations of one rule (design D12), not an oracle: a fault
//  both share passes. Its check, the property, its examples, and a
//  meta-test that feeds a planted defect's join (the key tie-break
//  reversed) to the check. The drawn keys are ASCII, so an example ties
//  non-ASCII keys, which both break in NFC by their bytes.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P6.4: the index join's innermost record and placement agree.
extension PlacementPBT {
    /// The classes P6.4 requires to fire at least once: the key, end and
    /// start tie-breaks.
    static let driftAntecedents = [RecordGen.recordTie, RecordGen.startTie, RecordGen.endTie]

    /// `input`'s records that aren't top-level code.
    static func joinedRecords(of input: PlacementCase) -> [FunctionRecord] {
        input.records.filter { $0.kind != .topLevelCode }
    }

    /// Whether `joined`, the key of the join's innermost record at each of
    /// `input`'s points (nil for none), agrees with `placed`, the place on
    /// every role there: the place is that record, or no record where the
    /// join has none. Records an issue for each breach, the first few by
    /// name.
    static func checkDrift(_ input: PlacementCase, joined: [String?], placed: [PositionPlacement.Place]) -> Bool {
        guard joined.count == input.points.count, placed.count == input.points.count else {
            return report(
                ["gives \(joined.count) joins and \(placed.count) places for \(input.points.count) positions"],
                subject: "joining and placing"
            )
        }
        let breaches = input.points.indices.compactMap { index -> String? in
            let point = input.points[index].testDescription
            switch (joined[index], placed[index]) {
            case let (key?, .record(placedKey)):
                return key == placedKey ? nil : "joins \(point) to \(key) but places it on \(placedKey)"

            case let (key?, place):
                return "joins \(point) to \(key) but places it as \(place)"

            case let (nil, .record(placedKey)):
                return "joins \(point) to no record but places it on \(placedKey)"

            case (nil, _):
                return nil
            }
        }
        return report(breaches, subject: "joining and placing")
    }

    /// The key of the innermost of `records` holding `position` by a join
    /// whose key tie-break is reversed, a planted defect: the latest start,
    /// then the earliest end, then the greatest key.
    static func reversedJoin(of records: [FunctionRecord], holding position: SourcePosition) -> String? {
        records.filter { $0.range.contains(position) }.min { lhs, rhs in
            if lhs.range.start != rhs.range.start {
                return rhs.range.start < lhs.range.start
            }
            if lhs.range.end != rhs.range.end {
                return lhs.range.end < rhs.range.end
            }
            return lhs.key > rhs.key
        }?.key
    }

    // MARK: P6.4

    /// Invariant: for records that aren't top-level code, the index join's
    /// innermost record holding a position is the record placing on every
    /// role gives, and where the join has none the place is no record.
    /// Why it holds: both state the rule "the latest start, then the
    /// earliest end, then the key, in NFC by its bytes" (`USRJoin`'s
    /// header and its `innermost(of:holding:)` doc comment,
    /// `PositionPlacement`'s header; PRD §6.1, the join and the placement).
    /// Why it might not: top-level code is left out (the join gives it no
    /// definition); the join takes the file's records, in a drawn order
    /// (P6.2's input), since its contract is order-free though its callers
    /// pass them outer before inner; a defect both copies share passes (a
    /// drift guard, design D12); the drawn keys are ASCII, so a non-ASCII
    /// tie is left to `joinAgreesOnNonASCIIKeys`.
    /// Oracle: differential between two implementations; planted defects:
    /// the join's key tie-break reversed and its end tie-break dropped,
    /// each detected in 20 of 20 runs (step 22), and its start tie-break
    /// dropped and its start comparison made `!=`, each in 20 of 20
    /// (SwiftMutator, review); the reversed join (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "the index join's innermost record agrees with placing on every role, for records that aren't top-level code",
        .timeLimit(PBTBudget.timeLimit)
    )
    func joinAgreesWithPlacement() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.placeRuns), input: RecordGen.placementOrders) { order in
            PBTTrace.note(order)
            let input = order.input
            RecordGen.placementLabels(of: input).forEach(tally.fire)
            let records = order.records.filter { $0.kind != .topLevelCode }
            let placement = PositionPlacement(
                records: records,
                types: input.types,
                topLevelLines: [:],
                fileScopedTypes: [:],
                roles: .every
            )
            let joined = input.points.map { point in
                USRJoin.innermost(of: records.filter { $0.file == point.file }, holding: point.position)?.key
            }
            let placed = input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
            if Self.checkDrift(input, joined: joined, placed: placed) == false {
                PBTTrace.firstFailure(order, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.driftAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the join and placement agree on twins of one range and of one start")
    func joinAgreesOnTwins() {
        let input = Self.tiedCase
        let records = Self.joinedRecords(of: input)
        let placement = PositionPlacement(
            records: records,
            types: input.types,
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .every
        )

        let joined = input.points.map { point in
            USRJoin.innermost(of: records.filter { $0.file == point.file }, holding: point.position)?.key
        }
        let placed = input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }

        #expect(Self.checkDrift(input, joined: joined, placed: placed))
        #expect(Set(joined.compactMap(\.self)) == ["Lib::!1 func run() [0]", "Lib::~2 func run() [0]"])
    }

    @Test("the join and placement break a key tie alike on non-ASCII keys, whichever record is listed first")
    func joinAgreesOnNonASCIIKeys() {
        let span = USRJoinRuleTests.span((2, 1), (4, 2))
        let position = SourcePosition(line: 3, column: 1)
        for listing in IndexOrderTests.listings {
            for listed in listing.listed {
                let records = listed.map { USRJoinRuleTests.function("Lib::" + $0, span) }
                let placement = PositionPlacement(
                    records: records,
                    types: [],
                    topLevelLines: [:],
                    fileScopedTypes: [:],
                    roles: .every
                )

                let joined = USRJoin.innermost(of: records, holding: position)?.key ?? ""
                let place = placement.place(at: position, end: nil, in: USRJoinRuleTests.file)

                guard case let .record(placed) = place else {
                    Issue.record("places \(listed) as \(place)")
                    continue
                }
                #expect(Array(joined.utf8) == Array(placed.utf8))
                #expect(Array(joined.utf8) == Array(("Lib::" + listing.first).utf8))
            }
        }
    }

    @Test("the join and placement agree on nested test records, top-level code left out")
    func joinAgreesOnNesting() {
        for input in [Self.testCase, Self.topLevelCase] {
            let records = Self.joinedRecords(of: input)
            let placement = PositionPlacement(
                records: records,
                types: input.types,
                topLevelLines: [:],
                fileScopedTypes: [:],
                roles: .every
            )

            let joined = input.points.map { point in
                USRJoin.innermost(of: records.filter { $0.file == point.file }, holding: point.position)?.key
            }
            let placed = input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }

            #expect(Self.checkDrift(input, joined: joined, placed: placed))
            #expect(records.count == input.records.count - input.topLevelLines.count)
        }
    }

    @Test("P6.4's check detects a planted defect: the join's key tie-break reversed")
    func driftCheckDetectsReversedJoin() {
        let input = Self.tiedCase
        let records = Self.joinedRecords(of: input)
        let placement = PositionPlacement(
            records: records,
            types: input.types,
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .every
        )
        let joined = input.points.map { point in
            Self.reversedJoin(of: records.filter { $0.file == point.file }, holding: point.position)
        }
        let placed = input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }

        PlantedDefect.expectDetected("the join's key tie-break reversed", sourceLocation: #_sourceLocation) {
            Self.checkDrift(input, joined: joined, placed: placed)
        }
    }
}
