//
//  AnchorPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  P6.5's check: what a snippet's anchors must be in each of the twelve
//  layouts, read against `ByteAnchor`. A point the file holds at a
//  scalar's first byte, or at its end, has an anchor in either direction,
//  at a scalar's first byte inside a token's text, and the one the
//  snippet's own token spans give: the point itself on a token's text;
//  else forward on the first token starting after it, back on the last
//  token ending at or before it, at that token's last scalar, each
//  falling back to the other when there is none. A point the file
//  doesn't hold has none; with a byte order mark, every anchor is the one
//  without it, 3 columns later on line 1; with CR LF or mixed breaks,
//  every anchor of a point both layouts draw is the one with LF breaks. A
//  point drawn inside a scalar or inside a CR LF is the generator's
//  fault, reported as one.
//

@testable import SwiftStatsCore
import Testing

/// P6.5's check.
extension AnchorPBT {
    /// The words that end a breach of the token law, telling it from the
    /// other laws' breaches.
    static let tokenLaw = "where the snippet's tokens put it"

    /// `position` as `line:column`.
    static func text(of position: SourcePosition?) -> String {
        position.map { "\($0.line):\($0.column)" } ?? "none"
    }

    /// The bytes of `reference.bytes` that `snippet`'s tokens span, in
    /// order.
    static func tokenBytes(of snippet: AnchorSnippet, reference: ByteAnchor) -> [Range<Int>] {
        snippet.tokens.enumerated().flatMap { index, spans in
            spans.map { span in
                let start = reference.lineStarts[index] - 1
                return (start + span.lowerBound)..<(start + span.upperBound)
            }
        }
    }

    /// The offset in `reference.bytes` of the first byte of `token`'s last
    /// scalar.
    static func lastScalar(of token: Range<Int>, in reference: ByteAnchor) -> Int {
        var offset = token.upperBound - 1
        while offset > token.lowerBound, reference.isScalarStart(offset) == false {
            offset -= 1
        }
        return offset
    }

    /// The anchors the spans of `snippet`'s tokens give the point at
    /// `offset` of a file read by `reference`, as records count positions:
    /// the point itself on a token's text; else forward on the first token
    /// starting after it, falling back to the last token ending at or
    /// before it, at its last scalar, and back the other way round. Nil
    /// when the snippet has no token.
    static func tokenAnchors(
        at offset: Int,
        snippet: AnchorSnippet,
        reference: ByteAnchor
    ) -> (forward: SourcePosition, back: SourcePosition)? {
        let tokens = tokenBytes(of: snippet, reference: reference)
        if tokens.contains(where: { $0.contains(offset) }) {
            let own = reference.position(of: offset)
            return (own, own)
        }
        let next = tokens.first { $0.lowerBound >= offset }.map { reference.position(of: $0.lowerBound) }
        let previous = tokens.last { $0.upperBound <= offset }.map { token in
            reference.position(of: lastScalar(of: token, in: reference))
        }
        guard let forward = next ?? previous, let back = previous ?? next else {
            return nil
        }
        return (forward, back)
    }

    /// The breaches of the first two laws and of the token law at
    /// `anchor`, a point of a file read by `reference` and laid out from
    /// `snippet`.
    static func pointBreaches(_ anchor: PointAnchor, snippet: AnchorSnippet, reference: ByteAnchor) -> [String] {
        let point = anchor.point
        if reference.isInsideLineBreak(line: point.line, column: point.column) {
            return ["is drawn inside a CR LF at \(text(of: point))"]
        }
        guard let offset = reference.offset(line: point.line, column: point.column) else {
            return [("forward", anchor.forward), ("back", anchor.backward)].compactMap { way, found in
                found.map { "anchors \(text(of: point)), outside the file, \(way) at \(text(of: $0))" }
            }
        }
        guard reference.isScalarStart(offset) || offset == reference.bytes.count else {
            return ["is drawn inside a scalar at \(text(of: point))"]
        }
        let wanted = tokenAnchors(at: offset, snippet: snippet, reference: reference)
        let ways = [("forward", anchor.forward, wanted?.forward), ("back", anchor.backward, wanted?.back)]
        return ways.compactMap { way, found, expected in
            guard let found else {
                return "gives \(text(of: point)), which the file holds, no anchor \(way)"
            }
            guard let byte = reference.offset(of: found), reference.isScalarStart(byte) else {
                return "anchors \(text(of: point)) \(way) at \(text(of: found)), not a scalar's first byte"
            }
            let column = found.column - (found.line == 1 ? reference.markLength : 0)
            guard snippet.holdsToken(line: found.line, column: column) else {
                return "anchors \(text(of: point)) \(way) at \(text(of: found)), outside every token's text"
            }
            guard let expected, found != expected else {
                return nil
            }
            return "anchors \(text(of: point)) \(way) at \(text(of: found)), not \(text(of: expected)), \(tokenLaw)"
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
        report(anchorBreaches(snippet, readings: readings), subject: "anchoring a snippet's points")
    }

    /// The breaches of P6.5's laws in `readings`, `snippet`'s anchors in
    /// every layout, each naming its layout.
    static func anchorBreaches(_ snippet: AnchorSnippet, readings: [Reading]) -> [String] {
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
        return breaches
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
