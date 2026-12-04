@testable import SwiftStatsCore
import Testing

/// Examples of the coverage properties past design D9's two or three per
/// property, moved out of `CoveragePBT` so each keeps running outside the
/// property suites: two pins of llvm's segment builder, an empty region no
/// region holds (outside P2.2's domain, so it doesn't call P2.2's check)
/// and an empty region that comes last (P2.3); and a pin of a rule awaiting
/// a decision, a gap's region-entry segment on a line that ran.
@Suite("Coverage export and line rule: more examples")
struct CoverageExampleTests {
    @Test("""
        an empty region no region holds gives its own count until the next region starts, as llvm's builder does, \
        so the lines between map though no region holds them; last, it gives none
        """)
    func unheldEmptyRegion() {
        // A pin of llvm's behaviour outside P2.2's domain: it doesn't call
        // `checkPointwise`, whose law fails on the leading case.
        let leading = [
            CoveragePBT.region((1, 3), (1, 3), 5, kind: CoverageRegion.codeKind),
            CoveragePBT.region((3, 1), (4, 1), 1, kind: CoverageRegion.codeKind)
        ]
        let trailing = [
            CoveragePBT.region((1, 1), (2, 1), 1, kind: CoverageRegion.codeKind),
            CoveragePBT.region((3, 2), (3, 2), 5, kind: CoverageRegion.codeKind)
        ]

        let segments = CoverageSegmentBuilder.segments(of: leading)
        let lines = CoverageLineIterator.lines(of: segments)
        let trailingSegments = CoverageSegmentBuilder.segments(of: trailing)
        let trailingLines = CoverageLineIterator.lines(of: trailingSegments)

        #expect(BruteForceCoverage.count(at: SourcePosition(line: 2, column: 1), segments: segments) == 5)
        #expect(BruteForceCoverage.count(at: SourcePosition(line: 2, column: 1), regions: leading) == nil)
        #expect(lines.map(CoveragePBT.shown) == ["1:5", "2:5", "3:5", "4:1"])
        #expect(trailingLines.map(CoveragePBT.shown) == ["1:1", "2:1"])
        #expect(BruteForceCoverage.count(at: SourcePosition(line: 3, column: 2), segments: trailingSegments) == nil)
    }

    @Test("""
        an empty region that comes last is a skipped start, unmapping its line, and a skipped region added after it \
        makes it a counted entry, mapping the line, as llvm's builder does
        """)
    func emptyRegionComingLast() {
        let enclosing = CoveragePBT.region((1, 1), (1, 3), 1, kind: CoverageRegion.gapKind)
        let empty = CoveragePBT.region((1, 1), (1, 1), 1, kind: CoverageRegion.codeKind)
        let skipped = CoveragePBT.region((1, 2), (1, 3), 0, kind: CoverageRegion.skippedKind)

        let alone = CoverageLineIterator.lines(of: CoverageSegmentBuilder.segments(of: [enclosing, empty]))
        let added = CoverageLineIterator.lines(of: CoverageSegmentBuilder.segments(of: [enclosing, empty, skipped]))

        #expect(alone.isEmpty)
        #expect(added.map(CoveragePBT.shown) == ["1:0"])
    }

    @Test("""
        a line that ran, holding the region-entry segment of count 0 an empty region in an unrun gap region gets, \
        is partly run by PRD §7.8's words; the line rule leaves gap segments out (a decision awaited)
        """)
    func gapEntryOnRunLine() {
        // Code run 5 times from 1:1, an unrun gap region from 1:3 holding
        // an empty code region there, and code after it, so the empty
        // region isn't last. llvm's builder, which both segment builders
        // follow, gives the empty region's entry the gap's count and the
        // gap flag; `coverage-check.py`'s `line_stats` counts that entry as
        // a region that didn't run, `CoverageLineIterator` leaves every gap
        // segment out of a line's starts (llvm's `isStartOfRegion`). Found
        // by the step-27 differential's export: every disagreement left on
        // 2,000 segment cases was this one.
        let regions = [
            CoveragePBT.region((1, 1), (4, 1), 5, kind: CoverageRegion.codeKind),
            CoveragePBT.region((1, 3), (2, 1), 0, kind: CoverageRegion.gapKind),
            CoveragePBT.region((1, 3), (1, 3), 5, kind: CoverageRegion.codeKind),
            CoveragePBT.region((3, 1), (3, 4), 5, kind: CoverageRegion.codeKind)
        ]

        let segments = CoverageSegmentBuilder.segments(of: regions)
        let lines = CoverageLineIterator.lines(of: segments)

        #expect(segments.contains(CoverageSegment(
            line: 1,
            column: 3,
            executionCount: 0,
            hasCount: true,
            isRegionEntry: true,
            isGapRegion: true
        )))
        #expect(lines.map(CoveragePBT.shown) == ["1:5", "2:0", "3:5", "4:5"])
        withKnownIssue("Awaiting a decision: does a gap's region-entry segment of count 0 make a line partly run?") {
            #expect(lines.first?.partlyRun == true)
        }
    }
}
