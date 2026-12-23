//
//  LinksFixture.swift
//  SwiftStatsCoreTests
//
//  The Links fixture (issue 57): a package whose tests call its functions
//  in every way the link rule tells apart, with the index its coverage
//  build wrote, recorded by `Scripts/record-links-fixture.sh`. A copy is
//  measured as a scan measures it and linked by the recorded index, the
//  test targets named as having run counting as having run every function.
//

import Foundation
@testable import SwiftStatsCore

/// Links the Links fixture's tests to its functions.
struct LinksFixture {
    /// The fixture's test target with every case but one.
    static let kitTests = "KitTests"
    /// The one whose only test calls `pad(by: Int)`.
    static let otherTests = "OtherTests"

    /// The measured copy.
    let fixture: BuildFixture
    /// The index its coverage build wrote.
    let snapshot: IndexSnapshot

    /// A measured copy with its recorded index.
    init() throws {
        fixture = try BuildFixture(.links)
        do {
            let package = try JSONDecoder().decode(
                DescribedPackage.self,
                from: RecordedFixture.links.data("describe.json")
            )
            let filter = try UnitFilter(root: fixture.root, scratch: fixture.build, package: package)
            snapshot = try IndexWalk.walk(try Self.source(for: fixture), filter: filter)
        } catch {
            fixture.remove()
            throw error
        }
    }

    /// The recorded index with `fixture`'s paths put back.
    static func source(for fixture: BuildFixture) throws -> RecordedIndexSource {
        try RecordedIndexSource(
            recording: RecordedFixture.links.data("reader.json"),
            restoring: IndexFixtureScan.restoring(fixture)
        )
    }

    /// The export of a coverage run of `fixture` that ran every production
    /// function once, and the name it gives each.
    static func export(of fixture: BuildFixture) -> (names: [String], text: String) {
        let production = fixture.measured.records.filter { $0.role == .production }
        let entries = production.enumerated().map { offset, record in
            let start = record.range.start
            let end = record.range.end
            return """
                {"name":"f\(offset)","count":1,"filenames":["\(fixture.root)/\(record.file)"],\
                "regions":[[\(start.line),\(start.column),\(end.line),\(end.column + 1),1,0,0,0]]}
                """
        }
        let files = Set(production.map(\.file)).sorted()
            .map { #"{"filename":"\#(fixture.root)/\#($0)","segments":[]}"# }
        let text = #"{"data":[{"files":[\#(files.joined(separator: ","))],"#
            + #""functions":[\#(entries.joined(separator: ","))]}],"#
            + #""type":"llvm.coverage.json.export","version":"3.0.1"}"#
        return (entries.indices.map { "f\($0)" }, text)
    }

    /// The fixture's production functions' tests, by key without the
    /// module, when the test targets `ran` ran them all and the coverage
    /// run skipped the tests `skipPatterns` match; those the index has no
    /// symbol for are absent.
    static func counts(ran: [String], skipPatterns: [String]) throws -> [String: CoverageTestCount] {
        let links = try Self()
        defer { links.fixture.remove() }
        return links.counts(from: links.snapshot, ran: ran, skipPatterns: skipPatterns)
    }

    /// The coverage records of the fixture's functions, by key, as the
    /// mapper gives them with `index`, when `KitTests` ran every one.
    func mapped(index: IndexSnapshot?) throws -> [String: CoverageRecord] {
        let mapper = CoverageMapper(
            measured: fixture.measured,
            targets: fixture.targets,
            root: fixture.package.root,
            excluded: [],
            skipPatterns: [],
            index: index
        )
        let export = Self.export(of: fixture)
        let profiles = CoverageProfiles(
            export: URL(fileURLWithPath: "/dev/null"),
            bundles: [Self.kitTests],
            testStatus: 0,
            hasExtraProfiles: false,
            counts: [Self.kitTests: Dictionary(uniqueKeysWithValues: export.names.map { ($0, Int64(1)) })]
        )
        let decoded = try CoverageExport.decode(Data(export.text.utf8))
        let report = mapper.report(of: decoded, profiles: profiles) { _ in [:] }
        return Dictionary(uniqueKeysWithValues: report.records.map { ($0.key, $0) })
    }

    /// The same counts with `snapshot` as the index.
    func counts(
        from snapshot: IndexSnapshot,
        ran: [String],
        skipPatterns: [String]
    ) -> [String: CoverageTestCount] {
        let links = CoverageIndexLinks(
            snapshot: snapshot,
            measured: fixture.measured,
            targets: fixture.targets,
            root: fixture.package.root,
            skipPatterns: skipPatterns
        )
        var counts: [String: CoverageTestCount] = [:]
        for record in fixture.measured.records where record.role == .production {
            counts[String(record.key.dropFirst("Kit::".count))] = links.linkedTests(of: record, targets: ran)
        }
        return counts
    }
}
