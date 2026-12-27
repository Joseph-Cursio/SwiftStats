//
//  MarkerJudgeTests.swift
//  SwiftStatsCoreTests
//
//  How a marker is judged when coverage says less than it does on a fresh
//  scan (PRD §8): coverage collected before store v9, and a line whose
//  markers SwiftProjectLint counts differently.
//

@testable import SwiftStatsCore
import Testing

/// Judging risk markers by coverage that doesn't say everything.
@Suite("Marker judge")
struct MarkerJudgeTests {
    /// `report` with `files` and `attachments`.
    private static func replacing(
        _ report: CoverageReport,
        files: [CoverageFileLines],
        attachments: [CoverageAttachment]
    ) -> CoverageReport {
        CoverageReport(
            records: report.records,
            attachments: attachments,
            unmapped: report.unmapped,
            dropped: report.dropped,
            bundles: report.bundles,
            tests: report.tests,
            saturated: report.saturated,
            files: files
        )
    }

    /// The verdicts on the markers in `file` by `judge`, by line.
    private static func verdicts(
        _ file: String,
        of snapshot: StoredSnapshot,
        by judge: MarkerJudge
    ) -> [Int: [MarkerVerdict]] {
        let rows = snapshot.findings.filter { $0.file == file && judge.isProduction($0) }
        return Dictionary(grouping: RiskMarker.markers(in: rows)) { $0.line ?? 0 }.mapValues { $0.map(judge.verdict) }
    }

    @Test("""
        coverage from before store v9 is judged as it was then, and the rule says so: a crash marker on a partly \
        run line is tested, unsure, and a type is tested by neither its attached code nor its initialisers
        """)
    func olderCoverage() throws {
        let snapshot = try RiskyFixture.storedBeforeVersion9()
        let judge = MarkerJudge(snapshot, coverage: try #require(snapshot.coverage?.report))

        let unsure = MarkerVerdict.tested(partlyRun: true)
        #expect(Self.verdicts(RiskyFixture.crash, of: snapshot, by: judge)[16] == [unsure])
        #expect(Self.verdicts(RiskyFixture.parts, of: snapshot, by: judge)[11] == [unsure, unsure])
        let noData = MarkerVerdict.noData(MarkerVerdict.typeWithoutData)
        let uses = Self.verdicts(RiskyFixture.uses, of: snapshot, by: judge)
        // An initialiser that ran, and attached code that may be a lazy
        // getter no test ran.
        #expect([uses[2], uses[11]] == [[.untested], [.untested]])
        // Attached code alone.
        #expect(uses[31] == [noData])
        // Only an initialiser, and nothing attached.
        #expect(uses[20] == [.untested])
        let computed = RiskyUntested.compute(snapshot)?.rule
        #expect(computed?.contains(RiskyUntested.olderLimit + RiskyUntested.limits) == true)
        let fresh = RiskyUntested.compute(try RiskyFixture.stored())?.rule
        #expect(fresh?.contains(RiskyUntested.olderLimit) == false)
        #expect(fresh?.contains(RiskyUntested.otherRuleLimit) == false)
    }

    @Test("coverage that another rule for crash markers judged is reported as it was stored, and the rule says so")
    func anotherRule() throws {
        let snapshot = try RiskyFixture.storedByAnotherRule()
        let computed = try #require(RiskyUntested.compute(snapshot))

        #expect(MarkerJudge.saysMarkers(snapshot))
        #expect(computed.rule.hasSuffix("; " + RiskyUntested.otherRuleLimit + RiskyUntested.limits))
        #expect(computed.rule.contains(RiskyUntested.olderLimit) == false)
        #expect(computed.scored.count == RiskyUntested.compute(try RiskyFixture.stored())?.scored.count)
    }

    @Test("""
        coverage a store from before v9 holds says nothing of markers, of what using a type runs or of generated \
        code, and the pool still leaves out a type whose functions are all in a generated file
        """)
    func olderStore() throws {
        let snapshot = try RiskyFixture.storedBeforeVersion9()
        let report = try #require(snapshot.coverage?.report)

        #expect(report.files.isEmpty == false && report.attachments.isEmpty == false)
        #expect(report.files.allSatisfy { $0.markers.isEmpty && $0.generated == false })
        #expect(report.attachments.allSatisfy { $0.onUse == nil && $0.generated == false })
        let types = MarkerJudge(snapshot, coverage: report).typesWithData()
        #expect(types.contains("Risky::Worked"))
        #expect(types.contains("Risky::GeneratedWorker") == false)
    }

    @Test("a file with functions is generated as the scan says, not as coverage carried from another scan does")
    func carriedGenerated() throws {
        let snapshot = try RiskyFixture.stored()
        let report = try #require(snapshot.coverage?.report)
        let files = report.files.map { file in
            CoverageFileLines(
                file: file.file,
                lines: file.lines,
                skipped: file.skipped,
                markers: file.markers,
                generated: true
            )
        }
        let judge = MarkerJudge(
            snapshot,
            coverage: Self.replacing(report, files: files, attachments: report.attachments)
        )

        #expect(Self.verdicts(RiskyFixture.crash, of: snapshot, by: judge).isEmpty == false)
        // It has no function, so only the coverage says.
        #expect(judge.filesWithData().contains(RiskyFixture.boxes) == false)
    }

    @Test("of the markers on a line, as many are untested as didn't run, and none is sure when their number differs")
    func mixedLines() throws {
        let snapshot = try RiskyFixture.stored()
        let report = try #require(snapshot.coverage?.report)
        let counted = { (unrun: Int, uncounted: Int, unsure: Int, total: Int) in
            let files = report.files.map { file in
                CoverageFileLines(
                    file: file.file,
                    lines: file.lines,
                    skipped: file.skipped,
                    markers: file.file != RiskyFixture.parts ? file.markers : [
                        CoverageMarkerLine(
                            line: 11,
                            rule: "forceUnwrap",
                            unrun: unrun,
                            uncounted: uncounted,
                            unsure: unsure,
                            total: total
                        )
                    ],
                    generated: file.generated
                )
            }
            let changed = Self.replacing(report, files: files, attachments: report.attachments)
            return Self.verdicts(RiskyFixture.parts, of: snapshot, by: MarkerJudge(snapshot, coverage: changed))[11]
        }

        let sure = MarkerVerdict.tested(partlyRun: false)
        let unsure = MarkerVerdict.tested(partlyRun: true)
        #expect(counted(0, 0, 0, 2) == [sure, sure])
        #expect(counted(1, 0, 0, 2) == [.untested, sure])
        #expect(counted(2, 0, 0, 2) == [.untested, .untested])
        // The file has three there, SwiftProjectLint two: which two?
        #expect(counted(1, 0, 0, 3) == [unsure, unsure])
        // Unless all of them agree.
        #expect(counted(3, 0, 0, 3) == [.untested, .untested])
        #expect(counted(0, 0, 0, 3) == [sure, sure])
        // Those no region holds have no data, and those that may not have
        // run are unsure.
        let noData = MarkerVerdict.noData(MarkerVerdict.signature)
        #expect(counted(1, 1, 0, 2) == [.untested, noData])
        #expect(counted(0, 1, 1, 2) == [noData, unsure])
        #expect(counted(0, 0, 1, 2) == [unsure, sure])
        #expect(counted(0, 3, 0, 3) == [noData, noData])
    }

    @Test("a marker is unsure on a line whose count is no real one, though the line counts as covered")
    func saturatedLine() throws {
        let snapshot = try RiskyFixture.stored()
        let report = try #require(snapshot.coverage?.report)
        let files = report.files.map { file in
            CoverageFileLines(
                file: file.file,
                lines: file.lines.map { run in
                    CoverageLineRun(start: run.start, end: run.end, count: run.ran ? Int64.max : 0, partlyRun: false)
                },
                skipped: file.skipped,
                markers: [],
                generated: file.generated
            )
        }
        let changed = Self.replacing(report, files: files, attachments: report.attachments)
        let verdicts = Self.verdicts(RiskyFixture.crash, of: snapshot, by: MarkerJudge(snapshot, coverage: changed))

        let all = verdicts.values.flatMap(\.self)
        #expect(all.contains(.tested(partlyRun: true)))
        #expect(all.contains(.tested(partlyRun: false)) == false)
    }
}
