//
//  DifferentialExportTests.swift
//  SwiftStatsCoreTests
//
//  The batch differential's exporter (design §6): it draws cases inside
//  the checkers' accounted domain (but for the few reports of `crosscheck`
//  with no `index` run) and writes each with what SwiftStats makes of it,
//  for `Scripts/differential-check.py` to compare with the checkers. Not a
//  property suite: nothing is asserted about the outputs, and it runs only
//  when `SWIFTSTATS_DIFFERENTIAL_EXPORT` names a folder (a scratch one, by an
//  absolute path: an empty value is unset, and a relative one is refused), so
//  a plain `swift test` skips it at no cost:
//
//      SWIFTSTATS_DIFFERENTIAL_EXPORT=<folder> swift test --filter DifferentialExportTests
//
//  `SWIFTSTATS_PBT_SCALE=<n>` multiplies the 2,000 cases per mode (2,300
//  for `crosscheck`); `SWIFTSTATS_DIFFERENTIAL_SEED=<base64 Xoshiro state>`
//  replaces the fixed base seeds. Format 1, per mode, in
//  `<folder>/<mode>/`:
//
//  - `manifest.json`, written last (none: the export didn't finish, don't
//    compare): `mode`, `format` (1), `seed` (the base seed, base64),
//    `cases` (how many), `casesFile` (`cases.jsonl`), `scale`, `generator`.
//  - `cases.jsonl`: one JSON object per case, in drawing order, each with
//    `id` (zero-padded decimal) and `seed`, the `Xoshiro` state it was
//    drawn from: `Xoshiro(seed:)` and the manifest's generator's
//    `run(using:)` redraw exactly that case.
//
//  Mode `build-lines` (`Scripts/index-check.py build-lines`). A case also
//  has `stderr`, `log` and `swift`, paths under `cases/` relative to the
//  mode folder, and `traits`, the generator's line traits (for sorting
//  results, not for comparing). `cases/<id>.stderr` and `.log` are a
//  build's standard error and task log as raw bytes: UTF-8, LF or CRLF,
//  the last line maybe unterminated, the log maybe empty.
//  `cases/<id>.json` is `BuildOutputReader.read(stderr:log:)`'s result in
//  the shape `build-lines --json` writes and `--compare` reads: `counters`
//  (`escapedLines`, `unparsedTimingLines`, `otherWarningLines`,
//  `functionEntries`, `expressionEntries`), `entries` (`kind`,
//  `hundredths`, `file`, `line`, `column`) and `diagnostics` (`severity`,
//  `place`, `file`, `macro`, `line`, `column`, `message`, `id`, `group`,
//  `origin` as `file`, `line`, `column` or null), plus `id` and `seed`.
//  Compare: `Accounting(stderr, log, None)` over the two files; a case is
//  accounted when it passes every test `report_accounting` makes (no
//  `BuildLines.classes` holds a class of `UNACCOUNTED_CLASSES`, each
//  line holding `ms<TAB>` is an entry, each excerpt echo repeats its
//  diagnostic, the log holds no timing entry, and the rest; drop and
//  count the others, by reason); then as `compare_parse` does: counters
//  equal, entries as multisets of `entry_identity`, diagnostics as sets
//  of `diagnostic_identity`. One
//  case by hand: `python3 -I -B Scripts/index-check.py build-lines
//  --stderr <stderr> --log <log> --compare <json>`.
//
//  Mode `segments` (`Scripts/coverage-check.py`). A case also has `kind`,
//  `regions` or `segments`, the input under that key, and `swift`. A
//  `regions` input is a record's regions, well nested, in any order, each
//  `[lineStart, columnStart, lineEnd, columnEnd, count, fileID,
//  expandedFileID, kind]`; its `swift` is `segments`, what
//  `CoverageSegmentBuilder.segments(of:)` builds, each `[line, column,
//  count, hasCount, isRegionEntry, isGapRegion]`, and `lines`, what
//  `CoverageLineIterator.lines(of:)` makes of those, each `[line, count,
//  partlyRun]`. Compare `build_segments([Region(r) for r in regions],
//  max)` with `swift.segments` (`max`: Swift keeps the largest count of
//  one range and kind, as the checker's record path does, never llvm's
//  sum) and `line_stats` of the checker's own segments with `swift.lines`.
//  A `segments` input is a file's export segments, sorted by line, then
//  column; its `swift` is `lines`; compare `line_stats(segments_of(...))`.
//  Every number is written whole. A saturated count may be spelled past
//  `Int64.max` (9223372036854775808 or 18446744073709551615): both sides
//  read it as `Int64.max` (the checker's `clamp`, Swift's
//  `CoverageCount`), and Swift's outputs write 9223372036854775807. No
//  count is below 0 (llvm writes unsigned counts, and the two sides'
//  partly-run tests, `<= 0` and `== 0`, differ only there); a segment
//  list's lines may start at `Int.min` or end on `Int.max`. Swift
//  decodes each input from the text written.
//
//  Mode `crosscheck` (`Scripts/coupling-check.py crosscheck`). A case also
//  has `generator`, the one of several that its `seed` redraws it with, and
//  `report`, a path under `cases/` relative to the mode folder.
//  `cases/<id>.json` is a scan report as `ScanReportEncoder` writes one,
//  holding drawn cross-check facts where a scan stores them, with
//  `CrossCheck.make`'s block of them as `syntaxCoupling.crossCheck`. What
//  isn't a fact is filled in, and lists a scan sorts are in the facts'
//  order. Compare `CrossModel(facts_from_scan(report)).block()` with the
//  block, by `check_cross_shape`, `compare_cross` and then value for value;
//  a case with an entry in the model's `problems` is dropped. One case by
//  hand: `python3 -I -B Scripts/coupling-check.py crosscheck <report>`.
//
//  The domain each mode draws, and what it leaves out, is in the headers
//  of `CheckerBuildGen` and `CheckerSegmentGen`, and of this suite's
//  `+CrossCheck` file.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Writes the differential's cases with SwiftStats' outputs.
@Suite(
    "Differential export",
    .enabled(if: DifferentialExport.folderPath != nil),
    .timeLimit(PBTBudget.timeLimit)
)
struct DifferentialExportTests {
    /// The build-output mode's name.
    static let buildLinesMode = "build-lines"
    /// The coverage segments mode's name.
    static let segmentsMode = "segments"
    /// The cross-check mode's name.
    static let crossCheckMode = "crosscheck"
    /// The folder under a mode's folder holding its case files.
    static let caseFolder = "cases"
    /// The build-output mode's base seed (arbitrary, fixed).
    static let buildLinesSeed = Xoshiro(seed: (0x6275_696C_642D_6C69, 0x6E65_7300_0000_0001, 27, 7))
    /// The segments mode's base seed (arbitrary, fixed).
    static let segmentsSeed = Xoshiro(seed: (0x7365_676D_656E_7473, 0x0000_0000_0000_0001, 27, 7))
    /// The cross-check mode's base seed (arbitrary, fixed).
    static let crossCheckSeed = Xoshiro(seed: (0x6372_6F73_7363_6865, 0x636B_0000_0000_0001, 12, 24))

    /// `lines` as the export writes a case's mapped lines: `[line, count,
    /// partlyRun]` each.
    static func json(_ lines: [CoverageLineIterator.Line]) -> String {
        SegmentCase.array(lines.map { [String($0.line), String($0.executionCount), String($0.partlyRun)] })
    }

    /// `segments` as the export writes them.
    static func json(_ segments: [CoverageSegment]) -> String {
        SegmentCase.array(segments.map { SegmentCase.fields(of: $0, count: String($0.executionCount)) })
    }

    @Test("build output is written with the reader's parse, in index-check.py build-lines' shape")
    func buildLines() throws {
        let folder = try DifferentialExport.prepare(Self.buildLinesMode)
        let cases = folder.appendingPathComponent(Self.caseFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: cases, withIntermediateDirectories: true)
        let seed = try DifferentialExport.seed(fallback: Self.buildLinesSeed)
        let count = DifferentialExport.cases
        var random = seed
        var index: [String] = []
        for number in 1...count {
            let identifier = DifferentialExport.identifier(number, of: count)
            let caseSeed = random.currentSeed
            let output = try CheckerBuildGen.output.run(using: &random, limit: DifferentialExport.attempts)
            let read = BuildOutputReader.read(stderr: output.stderr, log: output.log)
            var parse = BuildOutputExportTests.parse(read)
            parse["id"] = identifier
            parse["seed"] = caseSeed
            let paths = ["stderr", "log", "json"].map { Self.caseFolder + "/" + identifier + "." + $0 }
            try output.stderr.write(to: folder.appendingPathComponent(paths[0]))
            try output.log.write(to: folder.appendingPathComponent(paths[1]))
            let parsed = try JSONSerialization.data(withJSONObject: parse, options: DifferentialExport.jsonOptions)
            try parsed.write(to: folder.appendingPathComponent(paths[2]))
            index.append(try DifferentialExport.line([
                "id": identifier,
                "seed": caseSeed,
                "stderr": paths[0],
                "log": paths[1],
                "swift": paths[2],
                "traits": output.traits.map(\.rawValue).sorted()
            ]))
        }
        try DifferentialExport.writeCases(index, in: folder)
        try DifferentialExport.writeManifest(
            mode: Self.buildLinesMode,
            seed: seed,
            cases: count,
            generator: "CheckerBuildGen.output",
            in: folder
        )
    }

    @Test("coverage regions and segments are written with the builder's segments and the line rule's lines")
    func segments() throws {
        let folder = try DifferentialExport.prepare(Self.segmentsMode)
        let seed = try DifferentialExport.seed(fallback: Self.segmentsSeed)
        let count = DifferentialExport.cases
        let decoder = JSONDecoder()
        var random = seed
        var index: [String] = []
        for number in 1...count {
            let identifier = DifferentialExport.identifier(number, of: count)
            let caseSeed = random.currentSeed
            let drawn = try CheckerSegmentGen.input.run(using: &random, limit: DifferentialExport.attempts)
            let input = drawn.json
            let swift: String
            switch drawn.input {
            case .regions:
                let regions = try decoder.decode([CoverageRegion].self, from: Data(input.utf8))
                let built = CoverageSegmentBuilder.segments(of: regions)
                let lines = CoverageLineIterator.lines(of: built)
                swift = #"{"lines":"# + Self.json(lines) + #","segments":"# + Self.json(built) + "}"

            case .segments:
                let segments = try decoder.decode([CoverageSegment].self, from: Data(input.utf8))
                swift = #"{"lines":"# + Self.json(CoverageLineIterator.lines(of: segments)) + "}"
            }
            index.append(
                #"{"id":"\#(identifier)","kind":"\#(drawn.kind)","\#(drawn.kind)":\#(input),"#
                    + #""seed":"\#(caseSeed)","swift":\#(swift)}"#
            )
        }
        try DifferentialExport.writeCases(index, in: folder)
        try DifferentialExport.writeManifest(
            mode: Self.segmentsMode,
            seed: seed,
            cases: count,
            generator: "CheckerSegmentGen.input",
            in: folder
        )
    }
}
