import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of mutants' anchors (PRD §7.9, M6 design §3, design §4.3)
/// on snippets of simple tokens (`AnchorGen.snippets`), each laid out as
/// a file's bytes in all twelve layouts (`AnchorLayout`: a byte order mark
/// or none, LF, CR LF or mixed breaks, a break at the end or none) and
/// decoded as a scan decodes it (`ParsedFileHarness`). At every point the
/// snippet draws, `MutantAnchoring.anchor(line:column:operatorID:after:)`
/// is asked for the anchor forward (a logical connector's swap) and back
/// (a side effect removed), and `ByteAnchor`, a port of the M6 checker's
/// reading of the file's bytes, says which points the file holds and
/// which byte a position names, and the snippet's token spans which token
/// each anchor is on (P6.5). The twelve layouts are walked
/// within each run, not by `@Test(arguments:)`, so each snippet's layouts
/// are compared with each other (design D14's walk, per snippet). Points
/// lie at scalars' first bytes only (design B22, pinned in
/// `AnchorExampleTests.midScalarPointPinned`) and never inside a CR LF
/// (design B15, pinned in `AnchorExampleTests.lineBreakPointPinned`). The
/// property has its own examples, calling its check, and a meta-test that
/// feeds planted defects' anchors to that check.
@Suite("Mutant anchoring: properties", .tags(.pbt))
struct AnchorPBT {
    /// One point's anchors.
    struct PointAnchor: Sendable, Hashable, CustomTestStringConvertible {
        /// SwiftMutator's point, no byte order mark counted.
        let point: SourcePosition
        /// Its anchor for an operator anchored forward, as records count
        /// positions.
        let forward: SourcePosition?
        /// Its anchor for an operator anchored back.
        let backward: SourcePosition?

        /// The point and both anchors.
        var testDescription: String {
            "\(AnchorPBT.text(of: point)): \(AnchorPBT.text(of: forward)) forward, \(AnchorPBT.text(of: backward)) back"
        }
    }

    /// A snippet's anchors in one layout.
    struct Reading: Sendable {
        /// The layout.
        let layout: AnchorLayout
        /// The file's bytes, laid out.
        let bytes: [UInt8]
        /// The anchors of the points the layout draws, in their order; none
        /// when the bytes didn't decode.
        let anchors: [PointAnchor]
        /// Whether the bytes decoded as UTF-8.
        let isDecoded: Bool
    }

    /// The base runs of P6.5, the engine's 100: each run decodes and
    /// parses a snippet twelve times and anchors about forty points twice
    /// in each layout, about 22 ms a run in a debug build, and the user's
    /// decision of 2026-11-30 lets a property that parses snippets take up
    /// to 5 s serially (20 before, under design D4's 1 s cap). 100 runs
    /// take 2.20 s serially (`--no-parallel --filter 'PBT$'`, median of
    /// three runs, 2.09 to 2.22 s, load average 4.5 to 7.1), up from
    /// 0.44 s at 20. The rarest class it requires, an operator starting a
    /// line, fires in 308 of `AnchorGenTests`'s 1,000 snippets, so 100 runs
    /// miss it with chance `(1 - 0.308)^100`, about 10^-16 (design D14;
    /// 20 runs, at about 6 * 10^-4, left it unrequired); three lines or
    /// more come in 472 (about 2 * 10^-28; 3 * 10^-6 at 20), a token on a
    /// line after the first in 616 (about 3 * 10^-42), and the others in
    /// 782 or more.
    static let anchorRuns = 100
    /// The most breaches a failing check records one by one; the rest are
    /// counted in one more issue.
    static let shownBreaches = 3
    /// An operator whose anchor is forward: the next token's start.
    static let forwardOperator = "ChangeLogicalConnector"
    /// What `forwardOperator` makes.
    static let forwardAfter = "||"
    /// An operator whose anchor is back: the last character of the token
    /// before.
    static let backwardOperator = "RemoveSideEffects"
    /// The classes P6.5 requires to fire at least once.
    static let anchorAntecedents = [
        AnchorGen.multiByteEnd, AnchorGen.leadingOperator, AnchorGen.commentGap, AnchorGen.lineOneToken,
        AnchorGen.laterToken, AnchorGen.everyBreak
    ]

    /// A statement declaring `café`, a line comment after it, then a
    /// continuation starting with `≤` before `𝑥`: tokens ending in two-,
    /// three- and four-byte scalars, and a line starting with an operator.
    static let accented = AnchorSnippet(
        kinds: [.statement, .continuation],
        texts: ["let caf\u{E9} = 1 // note", "    \u{2264} \u{1D465}"],
        tokens: [[1..<4, 5..<10, 11..<12, 13..<14], [5..<8, 9..<13]]
    )
    /// A comment line, then a statement whose operands lie around block
    /// comments, then a blank line: no token on line 1, three lines.
    static let commented = AnchorSnippet(
        kinds: [.comment, .statement, .blank],
        texts: ["// \u{540D} \u{E9}", "let a = b /* c */ \u{B1} \u{540D}\u{524D}", "\t"],
        tokens: [[], [1..<4, 5..<6, 7..<8, 9..<10, 19..<21, 22..<28], []]
    )

    /// `snippet`'s anchors in every layout, decoded as a scan decodes
    /// them, for the examples and meta-tests (the property asks
    /// `MutantAnchoring` itself, design D3).
    static func readings(of snippet: AnchorSnippet) -> [Reading] {
        AnchorLayout.all.map { layout in
            let bytes = snippet.bytes(in: layout)
            guard let file = ParsedFileHarness.decoded(Data(bytes)) else {
                return Reading(layout: layout, bytes: bytes, anchors: [], isDecoded: false)
            }
            let anchoring = MutantAnchoring(file)
            let anchors = snippet.points(in: layout).map { point in
                PointAnchor(
                    point: point,
                    forward: anchoring.anchor(
                        line: point.line,
                        column: point.column,
                        operatorID: forwardOperator,
                        after: forwardAfter
                    ),
                    backward: anchoring.anchor(
                        line: point.line,
                        column: point.column,
                        operatorID: backwardOperator,
                        after: ""
                    )
                )
            }
            return Reading(layout: layout, bytes: bytes, anchors: anchors, isDecoded: true)
        }
    }

    /// The anchors of `snippet` in `layout`, by point, from `readings`.
    static func anchors(in layout: AnchorLayout, of readings: [Reading]) -> [SourcePosition: PointAnchor] {
        let found = readings.first { $0.layout == layout }?.anchors ?? []
        return Dictionary(found.map { ($0.point, $0) }) { first, _ in first }
    }

    // MARK: P6.5

    /// Invariant: an anchor of a point the file holds at a scalar's first
    /// byte (or at its end) is at a scalar's first byte inside a token's
    /// text, on the token the snippet's spans give (the point's own when it
    /// is on one; else the next token's start forward and the previous
    /// token's last scalar back, each falling back to the other); a point
    /// outside the file, other than the LF of a CR LF, has no anchor; a
    /// byte order mark moves line-1 anchors by exactly 3 columns and no
    /// other; CR LF and mixed breaks give the anchors LF breaks give.
    /// Why it holds: PRD §7.9 ("SwiftMutator's column is a UTF-8 byte
    /// column that doesn't count a byte order mark, so 3 is added on line 1
    /// of a file that has one"; each mutant's anchor is a token's start or
    /// the last character of a token); `MutantAnchoring`'s header ("a
    /// position inside a token of the file's syntax tree ... A point the
    /// file doesn't hold has no anchor"); the M6 checker's `Source`, which
    /// `ByteAnchor` ports, for which points a file holds.
    /// Why it might not: points are drawn at scalars' first bytes only
    /// (assumed: SwiftMutator writes columns there, design B22) and never
    /// on the LF of a CR LF (design B15: `MutantAnchoring` anchors it, the
    /// checker calls it outside); in a line, only each token's and each
    /// run of trivia's first and last scalar and every scalar of several
    /// bytes are drawn (the others share their run's anchors or are their
    /// own, `AnchorSnippet`); snippets are short lines of simple tokens set
    /// apart by trivia, with no string literal and no comment spanning
    /// lines.
    /// Oracle: `ByteAnchor` (a reference written from the M6 checker and
    /// PRD §7.9) and the snippet's token spans (structural, design D12)
    /// for the first two laws; metamorphic across layouts for the last
    /// two; planted defects: a last character's continuation bytes not
    /// stepped back over, the column's round trip dropped, the mark added
    /// on every line, the mark left off, lines read by a split on
    /// `Character("\n")`, a point just past a token taken as its own
    /// anchor, the end-of-file token kept as the token before a point,
    /// each detected in 20 of 20 runs (step 23), and SwiftMutator's
    /// mutants that anchor on the wrong token or character, each in 20 of
    /// 20 (review), the two drawn operators' ways swapped among them; five
    /// planted anchors (meta-tests). The token law takes the drawn
    /// operators' ways from `MutantAnchoring`'s rule (a logical
    /// connector's swap forward, a side effect removed back); which way
    /// any other operator anchors is outside these laws
    /// (`MutantAnchorTests` pins it).
    /// Tier: Strict (stop-ship).
    @Test(
        """
        an anchor of a point at a scalar's start is at a scalar's first byte of the token its spans give, a point \
        outside the file other than a CR LF's LF has none, a BOM moves line-1 anchors by 3, and CR LF or mixed \
        breaks anchor as LF does
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func anchorsAcrossLayouts() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.anchorRuns), input: AnchorGen.snippets) { snippet in
            PBTTrace.note(snippet)
            AnchorGen.labels(of: snippet).forEach(tally.fire)
            let readings = AnchorLayout.all.map { layout in
                let bytes = snippet.bytes(in: layout)
                guard let file = ParsedFileHarness.decoded(Data(bytes)) else {
                    return Reading(layout: layout, bytes: bytes, anchors: [], isDecoded: false)
                }
                let anchoring = MutantAnchoring(file)
                let anchors = snippet.points(in: layout).map { point in
                    PointAnchor(
                        point: point,
                        forward: anchoring.anchor(
                            line: point.line,
                            column: point.column,
                            operatorID: Self.forwardOperator,
                            after: Self.forwardAfter
                        ),
                        backward: anchoring.anchor(
                            line: point.line,
                            column: point.column,
                            operatorID: Self.backwardOperator,
                            after: ""
                        )
                    )
                }
                return Reading(layout: layout, bytes: bytes, anchors: anchors, isDecoded: true)
            }
            if Self.checkAnchors(snippet, readings: readings) == false {
                PBTTrace.firstFailure(snippet, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.anchorAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
