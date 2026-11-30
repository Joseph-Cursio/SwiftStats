//
//  AnchorPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  P6.5's check: what a snippet's anchors must be in each of the twelve
//  layouts, read against `ByteAnchor`. A point the file holds at a
//  scalar's first byte, or at its end, has an anchor in either direction,
//  at a scalar's first byte inside a token's text; a point it doesn't hold
//  has none; with a byte order mark, every anchor is the one without it,
//  3 columns later on line 1; with CR LF or mixed breaks, every anchor of
//  a point both layouts draw is the one with LF breaks. A point drawn
//  inside a scalar or inside a CR LF is the generator's fault, reported
//  as one.
//

@testable import SwiftStatsCore
import Testing

/// P6.5's check.
extension AnchorPBT {
    /// `position` as `line:column`.
    static func text(of position: SourcePosition?) -> String {
        position.map { "\($0.line):\($0.column)" } ?? "none"
    }

    /// The breaches of the first two laws at `anchor`, a point of a file
    /// read by `reference` and laid out from `snippet`.
    static func pointBreaches(_ anchor: PointAnchor, snippet: AnchorSnippet, reference: ByteAnchor) -> [String] {
        let point = anchor.point
        let ways = [("forward", anchor.forward), ("back", anchor.backward)]
        if reference.isInsideLineBreak(line: point.line, column: point.column) {
            return ["is drawn inside a CR LF at \(text(of: point))"]
        }
        guard let offset = reference.offset(line: point.line, column: point.column) else {
            return ways.compactMap { way, found in
                found.map { "anchors \(text(of: point)), outside the file, \(way) at \(text(of: $0))" }
            }
        }
        guard reference.isScalarStart(offset) || offset == reference.bytes.count else {
            return ["is drawn inside a scalar at \(text(of: point))"]
        }
        return ways.compactMap { way, found in
            guard let found else {
                return "gives \(text(of: point)), which the file holds, no anchor \(way)"
            }
            guard let byte = reference.offset(of: found), reference.isScalarStart(byte) else {
                return "anchors \(text(of: point)) \(way) at \(text(of: found)), not a scalar's first byte"
            }
            let column = found.column - (found.line == 1 ? reference.markLength : 0)
            return snippet.holdsToken(line: found.line, column: column)
                ? nil
                : "anchors \(text(of: point)) \(way) at \(text(of: found)), outside every token's text"
        }
    }

    /// `position` moved by `columns` when it is on line 1.
    static func shifted(_ position: SourcePosition?, by columns: Int) -> SourcePosition? {
        position.map { $0.line == 1 ? SourcePosition(line: 1, column: $0.column + columns) : $0 }
    }

    /// The breaches of `anchors` against `other`'s anchors of the same
    /// points, each moved by `columns` on line 1, at every point both have;
    /// `against` names `other`'s layout.
    static func pairBreaches(
        _ anchors: [PointAnchor],
        other: [PointAnchor],
        columns: Int,
        against: String
    ) -> [String] {
        let others = Dictionary(other.map { ($0.point, $0) }) { first, _ in first }
        return anchors.compactMap { anchor in
            guard let twin = others[anchor.point] else {
                return nil
            }
            let wanted = (forward: shifted(twin.forward, by: columns), back: shifted(twin.backward, by: columns))
            guard anchor.forward != wanted.forward || anchor.backward != wanted.back else {
                return nil
            }
            return "anchors \(text(of: anchor.point)) at \(text(of: anchor.forward)) forward and "
                + "\(text(of: anchor.backward)) back, not \(text(of: wanted.forward)) and \(text(of: wanted.back)) "
                + "as \(against)"
        }
    }

    /// Whether `readings`, `snippet`'s anchors in every layout, hold P6.5's
    /// laws, as the header says. Records an issue for each breach, the
    /// first few by name.
    static func checkAnchors(_ snippet: AnchorSnippet, readings: [Reading]) -> Bool {
        let byLayout = Dictionary(readings.map { ($0.layout, $0) }) { first, _ in first }
        var breaches = AnchorLayout.all.filter { byLayout[$0] == nil }.map { layout in
            "skips the layout (\(layout.testDescription))"
        }
        for reading in readings {
            let layout = reading.layout.testDescription
            guard reading.isDecoded else {
                breaches.append("doesn't decode (\(layout))")
                continue
            }
            let anchors = reading.anchors
            let reference = ByteAnchor(reading.bytes)
            breaches += anchors.flatMap { anchor in
                pointBreaches(anchor, snippet: snippet, reference: reference).map { "\($0) (\(layout))" }
            }
            if reading.layout.byteOrderMark, let plain = byLayout[reading.layout.withoutMark]?.anchors {
                let shift = ByteAnchor.byteOrderMark.count
                breaches += pairBreaches(anchors, other: plain, columns: shift, against: "without a BOM, moved by 3")
                    .map { "\($0) (\(layout))" }
            }
            if reading.layout.ending != .lineFeed, let fed = byLayout[reading.layout.withLineFeeds]?.anchors {
                breaches += pairBreaches(anchors, other: fed, columns: 0, against: "with LF breaks")
                    .map { "\($0) (\(layout))" }
            }
        }
        return report(breaches, subject: "anchoring a snippet's points")
    }

    /// Records an issue naming `subject`, in ASCII, for each of the first
    /// `shownBreaches` of `breaches`, and one counting the rest; whether
    /// there are none.
    static func report(_ breaches: [String], subject: String) -> Bool {
        for breach in breaches.prefix(shownBreaches) {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(breach)")))
        }
        if breaches.count > shownBreaches {
            Issue.record("\(subject) fails in \(breaches.count - shownBreaches) more ways")
        }
        return breaches.isEmpty
    }
}
