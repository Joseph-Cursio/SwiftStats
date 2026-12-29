//
//  SyntaxRecordJoinTests.swift
//  SwiftStatsCoreTests
//
//  The one join of SwiftCodeMetrics' records to SwiftStats' (M7b, design
//  §3.1, §9.2; step 2b): on the AllKinds and Coupling fixtures every
//  record's complexity, and the join's warnings, are what the join before
//  the walk gave (`LegacyComplexityJoin`, `functionMetrics` file by file),
//  and the module-pass record each one joined has the same scores; the
//  byte order mark's record joins; a package's `.swiftlint.yml` setting
//  of ignores_case_statements reaches the scores and the metrics; the
//  warnings' texts and order are unchanged; and a subscript with no score
//  warns unless it's scored through its accessors, which excuse nothing
//  else they are in.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The syntax record join.
@Suite("Syntax record join")
struct SyntaxRecordJoinTests {
    /// The two fixtures the join is checked on.
    static let fixtures: [String] = ["AllKinds", "Coupling"]

    /// The join's two warnings.
    private static func isJoinWarning(_ warning: ScanWarning) -> Bool {
        warning.message.hasPrefix("no complexity score for ") || warning.message.hasPrefix("complexity of ")
    }

    /// `source`'s records joined to the walk over `walked`, both as the
    /// one file of target `Lib`.
    private static func join(records source: String, walked: String) -> SyntaxRecordJoin.Joined {
        let inputs = SyntaxWalkHarness.single(walked)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        return SyntaxRecordJoin.join(CollectorHarness.collect(source), syntax: syntax, files: files)
    }

    @Test("every record's complexity and the join's warnings are the join before the walk's", arguments: fixtures)
    func complexityUnchanged(fixture: String) throws {
        let inputs = fixture == "Coupling" ? try SyntaxWalkHarness.coupling() : try SyntaxWalkHarness.allKinds()
        let measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        let unscored = measured.records.map { record in
            var copy = record
            copy.complexity = nil
            copy.coupling = nil
            return copy
        }
        let legacy = LegacyComplexityJoin.score(unscored, files: measured.parsed, ignoresCaseStatements: false)
        // The legacy join gives no coupling (step 3's values; FunctionCouplingTests).
        let uncoupled = measured.records.map { record in
            var copy = record
            copy.coupling = nil
            return copy
        }

        #expect(measured.records.isEmpty == false)
        #expect(measured.records.allSatisfy { $0.complexity != nil || $0.kind == .subscriptDeclaration })
        #expect(uncoupled == legacy.records)
        #expect(measured.warnings.filter(Self.isJoinWarning) == legacy.warnings)
    }

    @Test("each joined record's module-pass record has the scores functionMetrics gives", arguments: fixtures)
    func moduleRecordsCarried(fixture: String) throws {
        let inputs = fixture == "Coupling" ? try SyntaxWalkHarness.coupling() : try SyntaxWalkHarness.allKinds()
        let measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let unscored = measured.records.map { record in
            var copy = record
            copy.complexity = nil
            copy.coupling = nil
            return copy
        }
        let joined = SyntaxRecordJoin.join(unscored, syntax: syntax, files: measured.parsed)
        let legacy = LegacyComplexityJoin.score(unscored, files: measured.parsed, ignoresCaseStatements: false)

        #expect(joined.records == measured.records)
        #expect(joined.matches.count == joined.records.count)
        for (record, match) in zip(joined.records, joined.matches) {
            #expect((match == nil) == (record.complexity == nil), "\(record.key)")
            guard let match else {
                continue
            }
            let function = syntax.modules[match.module].analysis.functions[match.record]
            #expect(function.complexity == legacy.scores[LegacyComplexityJoin.joinKey(record)], "\(record.key)")
            #expect(function.couplingStatus == .computed, "\(record.key)")
            #expect(function.kind.swiftStatsKind == record.kind.rawValue)
        }
    }

    @Test("the record on line 1 of a file with a byte order mark joins, its column shifted by the mark")
    func byteOrderMark() throws {
        let inputs = try SyntaxWalkHarness.coupling()
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        let joined = SyntaxRecordJoin.join(measured.records, syntax: syntax, files: measured.parsed)
        let path = "Sources/CouplingCore/Bom.swift"
        let index = try #require(joined.records.firstIndex { $0.file == path && $0.name == "lineOne" })
        let match = try #require(joined.matches[index])
        let lines = try #require(syntax.modules[match.module].analysis.functions[match.record].lines)

        #expect(measured.parsed.contains { $0.file.path == path && $0.file.hasByteOrderMark })
        #expect(joined.records[index].complexity != nil)
        #expect(joined.records[index].range.start == SourcePosition(line: 1, column: 21))
        #expect(lines.startLine == 1)
        #expect(lines.startColumn == 18)
        #expect(joined.warnings.isEmpty)
    }

    @Test("a package whose .swiftlint.yml ignores case statements is scored so, and its metrics say so")
    func swiftLintSettingScored() throws {
        let settings = [nil, "cyclomatic_complexity:\n  ignores_case_statements: true\n"]
        let measured = try settings.map { text in
            var files = ["Sources/Lib/File.swift": SyntaxWalkHarness.switchSource]
            files[".swiftlint.yml"] = text
            let package = try TemporaryPackage(files)
            defer { package.remove() }
            return PackageScanner.measure(
                TargetResolver.resolve(try package.describer.describePackage(at: package.root)),
                root: package.root,
                configuration: SwiftStatsConfiguration(),
                moduleNames: ModuleNames(targets: package.targets),
                platformTable: SyntaxWalkHarness.fixtureTable
            )
        }
        let scores = try measured.map { try #require($0.records.first?.complexity) }
        let warnings = measured.flatMap(\.warnings)

        #expect(measured.map(\.metrics.swiftLintIgnoresCaseStatements) == [false, true])
        #expect(scores.map(\.swiftLintCompatible) == [4, 0])
        #expect(scores[0].decisionCount == scores[1].decisionCount)
        #expect(warnings.isEmpty)
    }

    @Test("a record with no score, and scores with no record, warn in record order then by join key")
    func warningTexts() {
        let missing = Self.join(records: "func alpha() {}\nfunc beta() {}\n", walked: "func alpha() {}\n")
        let extra = Self.join(
            records: "func alpha() {}\n",
            walked: "func alpha() {}\nfunc gamma() {}\n\n\n\n\n\n\n\nfunc delta() {}\n"
        )
        let file = "Sources/Lib/File.swift"

        #expect(missing.records.map { $0.complexity != nil } == [true, false])
        #expect(missing.matches.map { $0 != nil } == [true, false])
        #expect(missing.warnings == [ScanWarning(file: file, message: "no complexity score for Lib::func beta()")])
        #expect(extra.records.map { $0.complexity != nil } == [true])
        // By join key, so line 10's text comes before line 2's.
        let tail = " (inside a macro's arguments?) joins no record"
        #expect(extra.warnings == [
            ScanWarning(file: file, message: "complexity of delta() at line 10" + tail),
            ScanWarning(file: file, message: "complexity of gamma() at line 2" + tail)
        ])
    }

    @Test("a subscript with no score warns unless it's scored through its accessors")
    func unscoredSubscripts() {
        let accessors = "struct Aa {\n    subscript(name: String) -> Int {\n        get { 1 }\n        set {}\n    }\n"
        let joined = Self.join(
            records: accessors + "    subscript(index: Int) -> Int { index }\n}\n",
            walked: accessors + "\n}\n"
        )

        #expect(joined.warnings == [
            ScanWarning(
                file: "Sources/Lib/File.swift",
                message: "no complexity score for Lib::Aa::subscript(_: Int) -> Int"
            )
        ])
    }

    @Test("a function with no score warns though it holds an accessor, a local computed variable's")
    func unscoredFunctionAroundAnAccessor() {
        let beta = "func beta() -> Int {\n    var inner: Int { 1 }\n    return inner\n}\n"
        let joined = Self.join(records: "func alpha() {}\n" + beta, walked: "func alpha() {}\n")
        let accessor = joined.records.last

        #expect(accessor?.kind == .accessor)
        #expect(accessor?.parentKey == "Lib::func beta() -> Int")
        #expect(joined.warnings.map(\.message) == [
            "no complexity score for Lib::func beta() -> Int",
            "no complexity score for Lib::func beta() -> Int / var inner: Int { get }"
        ])
    }
}
