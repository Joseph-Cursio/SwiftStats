//
//  MarkdownCodeSpanSitesTests.swift
//  SwiftStatsCoreTests
//
//  Where the Markdown reports write code spans (design B13, decided U15).
//  Each report that puts a key, name, USR, bundle or path in a code span
//  writes it with `MarkdownCode.span`, so text holding a backtick stays one
//  span: shown per renderer, on fixture reports and hand-made items given
//  such text. Escaped identifiers put backticks in keys and names; USRs and
//  bundles hold none today, so theirs are made up. The effect collector's
//  `via` reasons reach the Tool disagreement table as written, so a callee
//  with an escaped name is shown there too, and a collector's failure
//  reason reaches the collectors table as written, so a command holding a
//  backtick is shown there (the reasons themselves are checked in
//  CollectorReasonSpanTests). And no source under Report/, Diff/,
//  Effects/, Adapters/ or Mutation/ opens a code span by hand before an
//  interpolation, so a span added later can't skip the helper. Scan/ is
//  left out: a warning there quotes a configuration key by hand.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Markdown code span sites")
struct MarkdownCodeSpanSitesTests {
    /// The SwiftStatsCore sources.
    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources/SwiftStatsCore")

    /// A backtick, then text with no backtick, quote or line break, then
    /// an interpolation: a code span written by hand around variable text.
    private static let handWritten = "`[^`\"\\n]*\\\\\\("

    /// The lines of the Swift files in the source directory `directory`
    /// that aren't comments, as "file:line: text".
    private static func codeLines(in directory: String) throws -> [String] {
        let folder = sources.appendingPathComponent(directory)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".swift") && $0 != "MarkdownCode.swift" }
            .sorted()
        return try names.flatMap { name in
            let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            return text.components(separatedBy: "\n").enumerated().compactMap { offset, line in
                line.trimmingCharacters(in: .whitespaces).hasPrefix("//")
                    ? nil
                    : "\(directory)/\(name):\(offset + 1): \(line)"
            }
        }
    }

    /// The last table row a report shows for one item of `name` drafted
    /// as `draft`.
    private static func row(_ name: SignalName, _ draft: SignalItem.Draft) throws -> String {
        let item = SignalItem(draft, rank: 1, score: 1, member: true)
        let signal = SignalResult(name: name, leftOut: nil, rule: "", candidates: 1, items: [item])
        return try #require(MarkdownSignals.render([signal], history: nil).last { $0.hasPrefix("|") })
    }

    /// `model` named `name`, with the ordinal `ordinal`.
    private static func named(_ name: String, like model: DeadCodeDeclaration, ordinal: Int) -> DeadCodeDeclaration {
        DeadCodeDeclaration(
            run: model.run,
            ordinal: ordinal,
            hint: model.hint,
            hintText: model.hintText,
            kind: model.kind,
            name: name,
            accessibility: model.accessibility,
            attributes: model.attributes,
            modifiers: model.modifiers,
            ids: [],
            modules: model.modules,
            entryClass: model.entryClass,
            file: model.file,
            line: model.line,
            column: model.column,
            place: model.place,
            owner: model.owner,
            module: model.module,
            strippedLines: nil
        )
    }

    /// `index` with `collisions` in place of its own.
    private static func replacing(_ index: IndexReport, collisions: [USRListing]) -> IndexReport {
        IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: index.records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: collisions,
            moduleEdges: index.moduleEdges,
            types: index.types,
            familyReferences: index.familyReferences,
            familyTypeReferences: index.familyTypeReferences,
            files: index.files,
            edgeLists: index.edgeLists
        )
    }

    @Test("no Markdown writer or stored reason opens a span by hand before an interpolation, or writes a lone backtick")
    func noHandWrittenSpans() throws {
        let lines = try ["Report", "Diff", "Effects", "Adapters", "Mutation"].flatMap(Self.codeLines(in:))
        let pattern = try NSRegularExpression(pattern: Self.handWritten)

        #expect(lines.count > 1_000)
        let found = lines.filter { line in
            let range = NSRange(line.startIndex..., in: line)
            return pattern.firstMatch(in: line, range: range) != nil || line.contains("\"`\"")
        }
        #expect(found.isEmpty)
    }

    @Test("the Coverage section spans an unmapped entry's demangled name and each test bundle")
    func coverage() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let report = try #require(scanned.report.coverage)
        let entry = try #require(report.unmapped.first)
        let status = try #require(scanned.report.collectors.first { $0.name == CoverageAdapter.name })
        let named = CoverageReport(
            records: report.records,
            attachments: report.attachments,
            unmapped: [entry.with(demangled: "Probe.`default`() -> Swift.Int")],
            dropped: report.dropped,
            bundles: ["Probe`Tests", "SwiftTestKitTests"],
            tests: report.tests,
            saturated: report.saturated,
            files: report.files
        )

        let lines = MarkdownCoverage.render(scanned.report.with(coverage: named, status: status, warnings: []))

        #expect(lines.contains("Test bundles: ``Probe`Tests``, `SwiftTestKitTests`."))
        #expect(lines.contains("| Sources/Probe/Excluded.swift | 2–4 | 1 | ``Probe.`default`() -> Swift.Int`` | "
            + "excluded |"))
    }

    @Test("the Dead code section spans a declaration's name, and the Index section a collision's key and USR")
    func deadCodeAndIndex() async throws {
        try await IndexHarness.scan(indexed: true) { snapshot in
            let dead = try #require(snapshot.report.deadCode)
            let model = try #require(dead.declarations.last { $0.run == .production && $0.isUnusedProduction })
            let ordinal = (dead.declarations.map(\.ordinal).max() ?? 0) + 1
            let declaration = Self.named("`default`()", like: model, ordinal: ordinal)
            let added = try IndexHarness.adding([declaration], to: snapshot)
            let index = try #require(snapshot.report.index)
            let status = try #require(snapshot.report.collectors.first { $0.name == IndexAdapter.name })
            let collision = USRListing(
                kind: .collision,
                subreason: nil,
                usr: "s:a`b",
                key: "IndexCore::func `default`() -> Int",
                symbolKind: nil,
                name: nil,
                file: "Sources/IndexCore/A.swift",
                line: 1,
                column: 6
            )

            let deadLines = MarkdownDeadCode.render(added.report, runs: [])
            let indexLines = MarkdownIndex.render(
                snapshot.report.with(index: Self.replacing(index, collisions: [collision]), status: status)
            )

            #expect(deadLines.contains { $0.contains(" | `` `default`() `` | ") })
            #expect(indexLines.contains(
                "| ``IndexCore::func `default`() -> Int`` | ``s:a`b`` | Sources/IndexCore/A.swift:1:6 |"
            ))
        }
    }

    @Test("dead but tested spans the covering declaration, and best property-test target each partner's key")
    func signals() throws {
        let dead = SignalItem.Dead(
            kind: "function.free",
            name: "`default`()",
            file: "Sources/Lib/F.swift",
            line: 3,
            via: .location,
            accessibility: "internal",
            deadWithTestsAsRoots: false
        )
        let targetJSON = """
            {"suggestions": [], "unkilled": [],
             "partners": [{"key": "Lib::func `default`() -> Int", "unkilled": []}]}
            """
        let target = try JSONDecoder().decode(SignalItem.PropertyTarget.self, from: Data(targetJSON.utf8))
        let draft = SignalItem.Draft(subject: "Lib::func f() -> Int", file: "Sources/Lib/F.swift", line: 3)
        var deadDraft = draft
        deadDraft.dead = dead
        var targetDraft = draft
        targetDraft.propertyTarget = target

        let deadRow = try Self.row(.deadButTested, deadDraft)
        let targetRow = try Self.row(.bestPropertyTarget, targetDraft)

        #expect(deadRow.contains(" | ``function.free `default`()`` via location | "))
        #expect(targetRow.contains(" | ``func `default`() -> Int``: 0 unkilled |"))
    }

    @Test("tool disagreement shows a via reason naming a callee with an escaped name as one span")
    func toolDisagreement() throws {
        let run = try EffectHarness.run(source: EffectHarness.escapedCallee)
        let inferred = try EffectHarness.inferred("Effects::func caller()", in: run)
        var draft = SignalItem.Draft(subject: "Effects::func caller()", file: "Sources/Effects/File.swift", line: 2)
        draft.property = SignalItem.Property(
            identity: "h1",
            template: "idempotence",
            tier: "Possible",
            score: 30,
            verified: false,
            blocked: false,
            decision: nil,
            partner: nil,
            testedBy: nil
        )
        draft.effect = SignalItem.Effect(inferred: inferred, purity: .refuted, source: .bodyInferred, shape: nil)

        let row = try Self.row(.toolDisagreement, draft)

        #expect(row.contains(" | Possible / 30 | calls `` `default`() `` | heuristic | 2 | bodyInferred | refuted |"))
    }

    @Test("the collectors table shows a failure reason quoting a command that holds a backtick as one span")
    func collectorReason() throws {
        let scanned = try CoverageFixture.snapshot(commit: "c1")
        let failure = ScanError.commandFailed("/tmp/a`b/swiftlint lint", 1, "x")
        let status = AdapterResult.failed("swiftlint", error: failure, options: []).status
        let run = CollectorRunInfo(
            name: status.name,
            state: status.state,
            reason: status.reason,
            version: nil,
            identity: nil,
            identityLabel: nil,
            options: status.options,
            durationMilliseconds: 0
        )
        let report = SnapshotReport(
            snapshot: scanned.info.with(run: run),
            signals: [],
            thresholds: SignalThresholds(),
            scan: scanned.report
        )

        let markdown = MarkdownReport.render(report).components(separatedBy: "\n")

        let row = try #require(markdown.first { $0.hasPrefix("| swiftlint |") })
        #expect(row.hasSuffix(" | ``/tmp/a`b/swiftlint lint`` exited with status 1: `x` |"))
    }

    @Test("a diff spans the USRs before and after, and each test bundle added or removed")
    func diff() throws {
        let side = #"{"package": "Lib", "commit": "c1", "isDirty": false, "date": "2026-12-04T00:00:00Z"}"#
        let json = """
            {"schemaVersion": 5, "older": \(side), "newer": \(side), "collectors": [],
             "families": [{"key": "Lib::func f() -> Int", "statuses": ["usr-changed"], "newFile": "Sources/Lib/F.swift",
                           "matchedBy": "key", "records": [], "changedRecords": [],
                           "usrChanges": [{"key": "Lib::func f() -> Int", "before": "s:a`b", "after": "s:a``c"}]}],
             "functions": [], "types": [], "rollups": [], "bundles": {"added": ["New`Tests"], "removed": ["OldTests"]},
             "warnings": []}
            """
        let diff = try JSONDecoder().decode(SnapshotDiffReport.self, from: Data(json.utf8))

        let markdown = MarkdownDiff.render(diff).components(separatedBy: "\n")

        #expect(markdown.contains("| `Lib::func f() -> Int` | ``s:a`b`` | ```s:a``c``` |"))
        #expect(markdown.contains("Test bundles added ``New`Tests``; removed `OldTests`."))
    }
}
