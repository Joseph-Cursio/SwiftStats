//
//  AnchorPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects' anchors for P6.5's meta-test (design D15), each
//  written as a function of the subject's own anchors: a token's last
//  character taken at its last byte rather than its first (the
//  continuation bytes not stepped back over); a byte order mark's 3 bytes
//  left off line 1; a point outside the file anchored as the point before
//  it (the round trip of line and column dropped); with CR LF or mixed
//  breaks, a point on a CR anchored forward whichever the operator; and
//  every point the file holds anchored on the last token's last scalar.
//  The last two keep every anchor at a scalar's first byte in a token, so
//  only the comparison with LF breaks detects the first of them, and only
//  the token law the second.
//

@testable import SwiftStatsCore
import Testing

/// P6.5's planted defects and their meta-test.
extension AnchorPBT {
    /// `readings` with each point's anchors changed by `change`, given the
    /// reading and the reference that reads its bytes.
    static func planted(
        _ readings: [Reading],
        change: (PointAnchor, Reading, ByteAnchor) -> PointAnchor
    ) -> [Reading] {
        readings.map { reading in
            let reference = ByteAnchor(reading.bytes)
            let changed = reading.anchors.map { change($0, reading, reference) }
            return Reading(layout: reading.layout, bytes: reading.bytes, anchors: changed, isDecoded: reading.isDecoded)
        }
    }

    /// `readings` as an anchoring that takes a token's last character at
    /// its last byte would give them: an anchor back, away from its point,
    /// on a scalar of several bytes, moved to that scalar's last byte.
    static func lastByteKept(_ readings: [Reading]) -> [Reading] {
        planted(readings) { anchor, _, reference in
            let own = SourcePosition(
                line: anchor.point.line,
                column: anchor.point.column + (anchor.point.line == 1 ? reference.markLength : 0)
            )
            guard let back = anchor.backward, back != own, let offset = reference.offset(of: back),
                  offset < reference.bytes.count, reference.bytes[offset] >= ByteAnchor.continuationMask else {
                return anchor
            }
            let rest = reference.bytes[(offset + 1)...].prefix { byte in
                byte & ByteAnchor.continuationMask == ByteAnchor.continuationBits
            }
            let moved = SourcePosition(line: back.line, column: back.column + rest.count)
            return PointAnchor(point: anchor.point, forward: anchor.forward, backward: moved)
        }
    }

    /// `readings` as an anchoring that leaves a byte order mark's 3 bytes
    /// off line 1 would give them.
    static func markIgnored(_ readings: [Reading]) -> [Reading] {
        planted(readings) { anchor, reading, _ in
            guard reading.layout.byteOrderMark else {
                return anchor
            }
            let shift = -ByteAnchor.byteOrderMark.count
            return PointAnchor(
                point: anchor.point,
                forward: shifted(anchor.forward, by: shift),
                backward: shifted(anchor.backward, by: shift)
            )
        }
    }

    /// `readings` as an anchoring that anchors a point outside the file as
    /// the point before it in the reading would give them.
    static func outsideClamped(_ readings: [Reading]) -> [Reading] {
        readings.map { reading in
            let reference = ByteAnchor(reading.bytes)
            var last: PointAnchor?
            let changed = reading.anchors.map { anchor in
                let isOutside = reference.offset(line: anchor.point.line, column: anchor.point.column) == nil
                let kept = isOutside
                    ? last.map { PointAnchor(point: anchor.point, forward: $0.forward, backward: $0.backward) }
                    : anchor
                last = kept ?? anchor
                return kept ?? anchor
            }
            return Reading(layout: reading.layout, bytes: reading.bytes, anchors: changed, isDecoded: reading.isDecoded)
        }
    }

    /// `readings` as an anchoring that, with CR LF or mixed breaks, anchors
    /// a point on a CR forward whichever the operator would give them.
    static func breakAnchoredForward(_ readings: [Reading]) -> [Reading] {
        planted(readings) { anchor, reading, reference in
            guard reading.layout.ending != .lineFeed,
                  let offset = reference.offset(line: anchor.point.line, column: anchor.point.column),
                  offset < reference.bytes.count, reference.bytes[offset] == ByteAnchor.carriageReturn else {
                return anchor
            }
            return PointAnchor(point: anchor.point, forward: anchor.forward, backward: anchor.forward)
        }
    }

    /// `readings`, `snippet`'s, as an anchoring that anchors every point
    /// the file holds on the last token's last scalar, either way, would
    /// give them.
    static func lastTokenAnchored(_ readings: [Reading], snippet: AnchorSnippet) -> [Reading] {
        planted(readings) { anchor, _, reference in
            guard reference.offset(line: anchor.point.line, column: anchor.point.column) != nil,
                  let last = tokenBytes(of: snippet, reference: reference).last else {
                return anchor
            }
            let position = reference.position(of: lastScalar(of: last, in: reference))
            return PointAnchor(point: anchor.point, forward: position, backward: position)
        }
    }

    @Test("""
        P6.5's check detects a planted defect that only the token law sees: every anchor on the last token's last \
        scalar
        """)
    func constantAnchorDetected() {
        let readings = Self.lastTokenAnchored(Self.readings(of: Self.accented), snippet: Self.accented)
        let breaches = Self.anchorBreaches(Self.accented, readings: readings)

        #expect(breaches.isEmpty == false)
        #expect(breaches.allSatisfy { $0.contains(Self.tokenLaw) })
        PlantedDefect.expectDetected("every anchor on the last token's last scalar", sourceLocation: #_sourceLocation) {
            Self.checkAnchors(Self.accented, readings: readings)
        }
    }

    @Test("""
        P6.5's check detects planted defects: a last character taken at its last byte, a BOM left off, a point \
        outside anchored, a CR anchored forward
        """)
    func anchorDefectsDetected() {
        let readings = Self.readings(of: Self.accented)

        #expect(Self.checkAnchors(Self.accented, readings: readings))
        PlantedDefect.expectDetected("a last character taken at its last byte", sourceLocation: #_sourceLocation) {
            Self.checkAnchors(Self.accented, readings: Self.lastByteKept(readings))
        }
        PlantedDefect.expectDetected("a BOM left off line 1", sourceLocation: #_sourceLocation) {
            Self.checkAnchors(Self.accented, readings: Self.markIgnored(readings))
        }
        PlantedDefect.expectDetected("a point outside the file anchored", sourceLocation: #_sourceLocation) {
            Self.checkAnchors(Self.accented, readings: Self.outsideClamped(readings))
        }
        PlantedDefect.expectDetected("a CR anchored forward", sourceLocation: #_sourceLocation) {
            Self.checkAnchors(Self.accented, readings: Self.breakAnchoredForward(readings))
        }
    }
}
