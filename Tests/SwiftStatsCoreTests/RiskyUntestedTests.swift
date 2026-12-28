//
//  RiskyUntestedTests.swift
//  SwiftStatsCoreTests
//
//  Risky + untested (PRD §8, M5) on the Risky fixture: its real coverage
//  run, recorded, with SwiftProjectLint's markers faked at each risky line
//  and SwiftStats' own implicitly unwrapped optionals; every marker's
//  verdict, the generated file's markers left out, and the signal's exact
//  rows, counts and payloads.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Risky untested")
struct RiskyUntestedTests {
    /// The verdict text of `verdict`, as the tests write it.
    private static func text(_ verdict: MarkerVerdict) -> String {
        switch verdict {
        case .noData(let reason):
            "no data: \(reason)"

        case .tested(let partlyRun):
            partlyRun ? "tested, partly run" : "tested"

        case .untested:
            "untested"
        }
    }

    @Test("every marker gets the verdict of the first case that applies, and only production markers are judged")
    func verdicts() throws {
        let snapshot = try RiskyFixture.stored()
        let coverage = try #require(snapshot.coverage?.report)
        let judge = MarkerJudge(snapshot, coverage: coverage)
        let markers = RiskMarker.markers(in: snapshot.findings.filter(judge.isProduction))

        let verdicts = markers.map { marker in
            "\(marker.file):\(marker.line ?? 0) \(marker.rule): \(Self.text(judge.verdict(marker)))"
        }

        #expect(verdicts.sorted() == Self.expectedVerdicts)
        #expect(markers.filter { $0.rule == "forceCast" }.map(\.isRace) == [false, false])
        // The test files' markers and the trap are never judged: a test
        // function's, and the global's in a file above every test function.
        #expect(markers.contains { $0.file.hasPrefix("Tests/") } == false)
        #expect(markers.contains { $0.rule == "unconditionalTrap" } == false)
        // Nor are the generated file's function, type and file markers, nor
        // the type's in the generated file holding no function.
        #expect(markers.contains { [RiskyFixture.generated, RiskyFixture.boxes].contains($0.file) } == false)
        #expect(snapshot.findings.contains { $0.file == RiskyFixture.boxes && $0.attachedTo == .type })
        let generated = snapshot.findings.filter { $0.file == RiskyFixture.generated }
        #expect(generated.map(\.attachedTo.rawValue).sorted() == ["file", "function", "type"])
        #expect(snapshot.findings.contains { $0.file.hasPrefix("Tests/") && $0.rule == "forceUnwrap" })
        #expect(snapshot.findings.contains { $0.file == "Tests/RiskyTests/Support.swift" && $0.attachedTo == .file })
    }

    @Test("the fixture lists the functions and types holding an untested marker, by score, then region coverage")
    func rows() throws {
        let snapshot = try RiskyFixture.stored()
        let signal = try SignalHarness.signal(.riskyUntested, of: snapshot)

        #expect(signal.leftOut == nil)
        // 37 production functions, 14 types and 4 files have coverage data;
        // the generated files' function, types and files aren't counted, the
        // types though stored-property initialisers are attached to them.
        #expect(signal.candidates == 55)
        let attached = snapshot.coverage?.report.attachments.filter { $0.attachedTo == .type }.map(\.owner)
        #expect(attached?.contains("Risky::GeneratedWorker") == true)
        #expect(attached?.contains("Risky::GeneratedBox") == true)
        #expect(signal.rule.hasPrefix(RiskyUntested.rule + "; 41 markers: 14 tested (1 unsure, counted with other "
            + "code), 20 untested, 7 with no coverage data (2 in a file with no coverage data, 1 in a function with no "
            + "coverage data, 1 in an inactive #if branch, 1 on a line with no code region in a function that ran, "
            + "1 on a line with no code region outside functions, 1 on a type with no coverage data); left out: "))
        #expect(signal.rule.contains("swiftprojectlint unconditionalTrap 1 (deliberate unreachable code)"))
        #expect(signal.rule.hasSuffix(RiskyUntested.limits))
        #expect(signal.members.count == signal.items.count)
        #expect(SignalHarness.rows(signal) == Self.expectedRows)
        #expect(signal.items.map(\.score) == [2] + Array(repeating: 1, count: 18))
    }

    @Test("markers none of which has coverage data leave it out with the reasons; without markers it lists none")
    func nothingToJudge() throws {
        let unmeasured = try RiskyFixture.stored(
            changedBy: "DELETE FROM functionCoverage; DELETE FROM coverageAttachment; DELETE FROM coverageLine"
        )
        let unmarked = try RiskyFixture.stored(changedBy: "DELETE FROM finding")

        let left = try SignalHarness.signal(.riskyUntested, of: unmeasured)
        let empty = try SignalHarness.signal(.riskyUntested, of: unmarked)

        // One more than the fixture's 41: only the coverage rows deleted say
        // that `GeneratedBox`'s file, which has no function, is generated.
        #expect(left.leftOut?.hasPrefix("none of the crash and race markers (42) has coverage data: ") == true)
        #expect(left.leftOut?.contains(" in a function with no coverage data") == true)
        #expect(left.rule.contains("; 42 markers: 0 tested (0 unsure, counted with other code), 0 untested, "
            + "42 with no "))
        #expect(empty.leftOut == nil && empty.items.isEmpty)
        #expect(empty.rule.contains("; 0 markers: 0 tested "))
    }

    @Test("region coverage orders by the exact share, so shares that print alike still order, and no data is last")
    func regionOrder() {
        let order = { (covered: Int, total: Int) in
            SignalSortKey(RiskyUntested.regionOrder(CoverageTally(covered: covered, total: total)))
        }
        let noData = SignalSortKey(RiskyUntested.regionOrder(nil))

        // Both read 0.01%, and both 99.99%, yet they order exactly.
        #expect(order(1, 200_001) < order(1, 10_001))
        #expect(order(9_999, 10_000) < order(19_999, 20_000))
        #expect(order(19_999, 20_000) < order(20_000, 20_000))
        #expect(order(0, 3) < order(1, 200_001))
        #expect(order(1, 2) == order(2, 4))
        #expect(order(20_000, 20_000) < noData)
        #expect(SignalSortKey(RiskyUntested.regionOrder(CoverageTally(covered: 0, total: 0))) == noData)
    }

    @Test("an item carries its markers by rule and its subject's coverage, and the JSON round-trips")
    func payloads() throws {
        let snapshot = try RiskyFixture.stored()
        let signal = try SignalHarness.signal(.riskyUntested, of: snapshot)
        let item = try #require(signal.items.first { $0.subject == "Risky::OnlyBuilt" })

        let json = try JSONSerialization.jsonObject(with: try ScanReportEncoder.encode(item)) as? [String: Any]
        let markers = json?["markers"] as? [String: Any]

        let keys: Set<String> = ["rank", "subject", "file", "line", "score", "member", "markers", "coverage"]
        #expect(json.map { Set($0.keys) } == keys)
        #expect(markers?["byRule"] as? [String: [Int]] == ["uncheckedSendable": [1, 1]])
        #expect(markers?["onPartlyRunLines"] as? Int == 0)
        // The type's initialiser and `work` (1 of 2 regions), and its
        // stored property's initialiser (1 of 1).
        #expect(item.coverage?.regions == CoverageTally(covered: 2, total: 3))
        #expect(try JSONDecoder().decode(SignalItem.self, from: try ScanReportEncoder.encode(item)) == item)
        // Untested, then all markers, by rule.
        let byRule = { (subject: String) in signal.items.first { $0.subject == subject }?.markers?.byRule }
        #expect(byRule("Risky::Crash::static func twice(_: Int?, _: Int?) -> Int") == ["forceUnwrap": [2, 2]])
        #expect(byRule("Risky::Crash::static func mixed(_: Int?, _: Bool) -> Int") == ["forceUnwrap": [1, 2]])
    }

    @Test(
        "an item says when a started program ran its function, or one of its type's, and is listed as before",
        arguments: [
            ("Risky::OnlyBuilt::func work()", "Risky::OnlyBuilt", "2/5 (40%)"),
            (
                "Risky::Crash::static func branch(_: Int?, _: Bool) -> Int",
                "Risky::Crash::static func branch(_: Int?, _: Bool) -> Int",
                "5/6 (83.33%)"
            )
        ]
    )
    func startedProgram(member: String, subject: String, lines: String) throws {
        let before = try SignalHarness.signal(.riskyUntested, of: try RiskyFixture.stored())
        let snapshot = try RiskyFixture.stored(startedProgramRan: member)

        let signal = try SignalHarness.signal(.riskyUntested, of: snapshot)

        #expect(snapshot.coverage?.report.records.filter { $0.inStartedPrograms == .ran }.map(\.key) == [member])
        #expect(signal.items.map(\.subject) == before.items.map(\.subject))
        #expect(signal.items.map(\.score) == before.items.map(\.score))
        #expect(signal.items.filter { $0.coverage?.inStartedPrograms == .ran }.map(\.subject) == [subject])
        let noted = SignalHarness.rows(signal).filter { $0.contains("started program") }
        #expect(noted.count == 1)
        #expect(noted.first?.contains("| \(lines), ran in a started program or loaded library |") == true)
        // What test-only production code and dead but tested show of it.
        let payloads = FunctionPayloads(snapshot)
        let marked = snapshot.functions.filter { payloads.coverage(of: $0)?.inStartedPrograms == .ran }
        #expect(marked.map(\.key) == [member])
    }

    @Test("findings merge only when tool, rule, file, line and a known column agree; other rules aren't markers")
    func markerIdentity() {
        let row = { (tool: String, rule: String, line: Int, column: Int?) in
            FindingRow(
                snapshotId: 1,
                tool: tool,
                rule: rule,
                kind: .defect,
                severity: "warning",
                message: "m",
                file: "Sources/Lib/Lib.swift",
                line: line,
                column: column,
                attachedTo: .function,
                owner: "Lib::func f()"
            )
        }
        var unscanned = row("swiftprojectlint", "forceUnwrap", 9, nil)
        unscanned.attachedTo = .unscanned
        let rows = [
            row("swiftprojectlint", "forceUnwrap", 3, nil),
            row("swiftprojectlint", "forceUnwrap", 3, nil),
            row("swiftstats", "implicitlyUnwrappedOptional", 4, 10),
            row("swiftstats", "implicitlyUnwrappedOptional", 4, 10),
            row("swiftstats", "implicitlyUnwrappedOptional", 4, 20),
            row("swiftlint", "force_unwrapping", 3, 5),
            row("swiftstats", "precondition", 5, 1),
            row("swiftprojectlint", "unsafeMemoryAPI", 6, nil),
            row("swiftprojectlint", "uncheckedSendable", 7, nil),
            row("swiftprojectlint", "forceCast", 8, nil),
            row("swiftlint", "force_cast", 8, 5),
            unscanned
        ]

        let markers = RiskMarker.markers(in: rows)

        #expect(markers.map { "\($0.rule)@\($0.line ?? 0):\($0.column ?? 0)" } == [
            "forceUnwrap@3:0", "forceUnwrap@3:0", "implicitlyUnwrappedOptional@4:10",
            "implicitlyUnwrappedOptional@4:20", "uncheckedSendable@7:0", "forceCast@8:0"
        ])
        #expect(markers.map(\.isRace) == [false, false, false, false, true, false])
    }
}
