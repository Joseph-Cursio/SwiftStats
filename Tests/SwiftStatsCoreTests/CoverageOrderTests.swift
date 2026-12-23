//
//  CoverageOrderTests.swift
//  SwiftStatsCoreTests
//
//  A coverage report lists its records, attachments, unmapped entries,
//  saturated places and files with keys, owners, names and paths in NFC
//  by their bytes (decided 2026-12-08), as the mapping writes them and as
//  `CoverageRows` reads them back. Each example lists both pairs of
//  `NFCPairs` both ways round and compares UTF-8 bytes. A respelled
//  prefix shows an order that followed the listing; the Hangul pair shows
//  `String <`'s wrong way round. A kept file's path ends in `.swift`,
//  past which `String <` already agrees, so saturated places are sorted
//  by their own order (`CoverageSaturation.order`), and files through
//  the rows. A failure reason names test bundles in the same order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The coverage report's orders, in NFC.
@Suite("Coverage orders in NFC")
struct CoverageOrderTests {
    /// The library file of the small package, as the export names it.
    private static let lib = #""@ROOT@/Sources/Lib/Lib.swift""#

    /// The library the mapping reads, when its records are replaced.
    private static let source = "public func first() -> Int {\n    1\n}\n"

    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// A production function record keyed `key`.
    private static func record(_ key: String) -> FunctionRecord {
        FindingMapperTests.record(key, range: FindingMapperTests.span((1, 1), (3, 2)))
    }

    /// A report holding `records`, `attachments` and `files` as listed.
    private static func report(
        records: [String],
        attachments: [String],
        files: [String]
    ) -> CoverageReport {
        let tally = CoverageTally(covered: 1, total: 1)
        return CoverageReport(
            records: records.map { key in
                CoverageRecord(
                    key: key,
                    lines: tally,
                    regions: tally,
                    testTargets: [],
                    reason: nil,
                    link: nil,
                    linkedTests: nil
                )
            },
            attachments: attachments.map { owner in
                CoverageAttachment(owner: owner, attachedTo: .type, lines: tally, regions: tally)
            },
            unmapped: [],
            dropped: CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 0),
            bundles: [],
            tests: "passed",
            saturated: [],
            files: files.map { CoverageFileLines(file: $0, lines: [], skipped: []) }
        )
    }

    @Test("the mapping lists records by key in NFC bytes, whatever order the scan gives them in")
    func records() throws {
        let small = try CoverageMapperTests.measured(Self.source)
        defer { small.package.remove() }
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                var measured = small.measured
                measured.records = listed.map { Self.record("Lib::" + $0) }
                let mapper = CoverageMapper(
                    measured: measured,
                    targets: small.targets,
                    root: small.package.root,
                    excluded: [],
                    skipPatterns: [],
                    index: nil
                )

                let report = mapper.report(
                    of: try CoverageMapperTests.export(files: "", functions: "", root: small.realRoot),
                    profiles: CoverageMapperTests.profiles([:])
                ) { _ in [:] }

                let keys = report.records.map(\.key)
                #expect(Self.bytes(keys) == Self.bytes(["Lib::" + listing.first, "Lib::" + listing.second]))
            }
        }
    }

    @Test("the mapping lists the attachments of two types by owner in NFC bytes, whichever is declared first")
    func attachments() throws {
        let files = """
            {"filename":\(Self.lib),"segments":[[2,24,1,true,true,false],[2,25,0,false,false,false],
             [5,24,1,true,true,false],[5,25,0,false,false,false]]}
            """
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let text = listed.map { "public struct \($0) {\n    public var value = 0\n}\n" }.joined()

                let report = try CoverageMapperTests.mapping(files: files, functions: "", text: text)

                #expect(report.attachments.map(\.attachedTo) == [.type, .type])
                let owners = report.attachments.map(\.owner)
                #expect(Self.bytes(owners) == Self.bytes(["Lib::" + listing.first, "Lib::" + listing.second]))
            }
        }
    }

    @Test("the mapping lists unmapped entries at one place by name in NFC bytes, whatever order the export gives")
    func unmapped() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let functions = listed.map { name in
                    #"{"name":"\#(name)","count":0,"filenames":[\#(Self.lib)],"regions":[[2,5,2,6,0,0,0,2]]}"#
                }

                let report = try CoverageMapperTests.mapping(
                    files: #"{"filename":\#(Self.lib),"segments":[]}"#,
                    functions: functions.joined(separator: ","),
                    text: Self.source
                )

                #expect(report.unmapped.map(\.reason) == [CoverageMapper.noCode, CoverageMapper.noCode])
                #expect(Self.bytes(report.unmapped.map(\.name)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("saturated places sort by file in NFC bytes, then line")
    func saturated() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let places = (listed + listed).enumerated().map { CoverageSaturation(file: $1, line: 9 - $0) }

                let sorted = places.sorted(by: CoverageSaturation.order)

                let files = [listing.first, listing.second]
                let lines = files.flatMap { file in
                    places.filter { Array($0.file.utf8) == Array(file.utf8) }.map(\.line).sorted()
                }
                #expect(Self.bytes(sorted.map(\.file)) == Self.bytes(files.flatMap { [$0, $0] }))
                #expect(sorted.map(\.line) == lines)
            }
        }
    }

    @Test("a failure reason names test bundles in NFC bytes, whatever order the build lists them in")
    func bundles() {
        let xctest = CoverageProfile.frameworks[0]
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let unknown = CoverageBundles.unknownBundles(listed, testTargets: [])
                let crashed = CoverageBundles.problem(groups: [], owners: [:], bundles: listed)

                let named = "\(listing.first).xctest and \(listing.second).xctest, which are no test targets"
                #expect(Self.bytes([unknown ?? ""]) == Self.bytes([
                    "coverage needs Swift Build's test bundles, one per test target, but the build made "
                        + named + " of the package"
                ]))
                #expect(Self.bytes([crashed ?? ""]) == Self.bytes([
                    "the \(xctest) test process for \(listing.first) wrote no profile (it crashed or was killed)"
                ]))
            }
        }
    }

    @Test("the rows read records, attachments and files back by key, owner and path in NFC bytes")
    func readBack() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let report = Self.report(records: listed, attachments: listed, files: listed)

                let read = CoverageRows.normalized(report)

                let first = Self.bytes([listing.first, listing.second])
                #expect(Self.bytes(read.records.map(\.key)) == first)
                #expect(Self.bytes(read.attachments.map(\.owner)) == first)
                #expect(Self.bytes(read.files.map(\.file)) == first)
            }
        }
    }
}
