//
//  PlacementPBT+EndDefects.swift
//  SwiftStatsCoreTests
//
//  P6.3's planted defects, each written as a function of the places a
//  correct placement gives (the end compared as it is, not the position
//  before it; a span ending on another line than its record's last kept
//  on it; a span ending past the type it goes to unmapped), and the
//  meta-tests that feed each defect's places to P6.3's check and expect
//  it to fail.
//

@testable import SwiftStatsCore
import Testing

/// P6.3's planted defects.
extension PlacementPBT {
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

    /// `placed` as a placement that leaves a span unmapped when the
    /// position before its end lies past the type it goes to, as it does
    /// for a record, would place each span: a planted defect.
    static func typeEndUnmapped(_ placed: [EndPlace], in input: PlacementCase) -> [EndPlace] {
        placed.map { span in
            guard case .type(let text) = span.free, let range = heldType(text, at: span.point, in: input)?.range,
                  SourcePosition(line: span.end.line, column: span.end.column - 1) > range.end else {
                return span
            }
            let past = PositionPlacement.Place.unmapped(PositionPlacement.pastRecord)
            return EndPlace(point: span.point, roles: span.roles, free: span.free, end: span.end, placed: past)
        }
    }

    // MARK: P6.3, planted defects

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

    @Test("P6.3's check detects a planted defect: a span ending past the type it goes to unmapped")
    func endCheckDetectsTypeEndUnmapped() {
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
                EndPlace(point: point, roles: .production, free: free, end: end, placed: free)
            }
        }

        PlantedDefect.expectDetected("a span ending past its type unmapped", sourceLocation: #_sourceLocation) {
            Self.checkEnds(input, placed: Self.typeEndUnmapped(placed, in: input))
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
