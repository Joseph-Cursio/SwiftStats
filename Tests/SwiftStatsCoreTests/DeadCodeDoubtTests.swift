//
//  DeadCodeDoubtTests.swift
//  SwiftStatsCoreTests
//
//  When dead-code results are said to be probably wrong
//  (`DeadCodeReport.doubt`): the run with tests as roots calls more than
//  half of the production functions outside generated files unused, in a
//  package of twenty or more.
//

@testable import SwiftStatsCore
import Testing

/// Results that call most of a package unused.
@Suite("Dead code: probably wrong results")
struct DeadCodeDoubtTests {
    /// A report whose `roots` run covers `records`.
    private static func report(covering records: some Sequence<FunctionRecord>) -> DeadCodeReport {
        DeadCodeReport(
            version: "3.28.0",
            runs: [],
            declarations: [],
            records: records.enumerated().map { offset, record in
                DeadCodeRecord(key: record.key, run: .roots, declaration: offset + 1, via: .usr)
            },
            dropped: [:],
            deadLines: [:]
        )
    }

    @Test("""
        functions in generated files count neither as unused nor among the functions, and the note says they are \
        left out when there are any
        """)
    func generatedFiles() throws {
        let package = try TemporaryPackage([
            "Sources/Lib/Own.swift": (0..<20).map { "func own\($0)() {}" }.joined(separator: "\n"),
            "Sources/Lib/Generated/Client.swift": (0..<60).map { "func made\($0)() {}" }.joined(separator: "\n")
        ])
        defer { package.remove() }
        let scan = try package.scan(tools: SnapshotHarness.noTools)
        let own = scan.records.filter { $0.name.hasPrefix("own") }
        let made = scan.records.filter { $0.name.hasPrefix("made") }
        try #require(own.count == 20 && made.count == 60)

        let unusedClient = Self.report(covering: made + own.prefix(10))
        #expect(unusedClient.doubt(records: scan.records, files: scan.files) == nil)
        let counted = unusedClient.doubt(records: scan.records, files: [])
        #expect(counted?.hasPrefix("70 of 80 production functions read") == true)
        #expect(Self.report(covering: own.prefix(11)).doubt(records: scan.records, files: scan.files)
            == "11 of 20 production functions outside generated files read as unused, so the dead-code results are "
            + "probably wrong: something that isn't scanned may use them")
        #expect(Self.report(covering: scan.records).doubt(records: made + own.prefix(19), files: scan.files) == nil)
    }
}
