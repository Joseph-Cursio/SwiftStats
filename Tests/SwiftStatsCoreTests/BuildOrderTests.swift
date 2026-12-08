//
//  BuildOrderTests.swift
//  SwiftStatsCoreTests
//
//  A build report lists its timed records by key, and its types and files
//  by what they attach to, then owner, keys and owners in NFC by their
//  bytes (decided 2026-12-08), as the timing mapper writes them and as
//  `BuildRows` reads them back. The build's warnings are listed by their
//  UTF-8 bytes, as findings are (decided 2026-12-03), and the build's
//  session names targets and changed files in NFC by their bytes. Each
//  example lists both pairs of `NFCPairs` both ways round and compares
//  UTF-8 bytes. A respelled prefix shows an order that followed the
//  listing; the Hangul pair shows `String <`'s wrong way round. For these
//  pairs UTF-8 bytes and NFC bytes agree.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The build report's orders, in NFC.
@Suite("Build orders in NFC")
struct BuildOrderTests {
    /// The small library's file.
    private static let file = "Sources/Lib/Lib.swift"

    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// The key of a free function `make()` returning the type `name`.
    private static func make(_ name: String) -> String {
        "Lib::func make() -> " + name
    }

    /// A function-body entry taking one hundredth at `line` and `column`
    /// of the small library's file under `root`.
    private static func entry(line: Int, column: Int, root: String) -> TimingEntry {
        TimingEntry(
            kind: .function,
            hundredths: 1,
            place: BuildPlace(path: root + "/" + file, line: line, column: column),
            declaration: nil
        )
    }

    /// A warning at line 1, column 13 of the small library's file under
    /// `root`, with `identifier` and `message`.
    private static func warning(root: String, identifier: String?, message: String) -> BuildDiagnostic {
        BuildDiagnostic(
            severity: .warning,
            location: .file(BuildPlace(path: root + "/" + file, line: 1, column: 13)),
            message: message,
            identifier: identifier,
            group: nil,
            origin: nil
        )
    }

    @Test("the mapper lists records by key and types by owner in NFC bytes, whichever is declared first")
    func mapped() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                // Two types, each with a stored property on its second line,
                // then two overloads of `make()`, one returning each.
                let types = listed.map { "public struct \($0) {\n    public var value = 0\n}\n" }
                let functions = listed.map { "public func make() -> \($0) { fatalError() }\n" }
                let library = try TimingFigureTests.Library(
                    TemporaryPackage([Self.file: (types + functions).joined()])
                )
                defer { library.package.remove() }
                let root = library.root

                let mapped = library.mapper.map([
                    Self.entry(line: 2, column: 16, root: root),
                    Self.entry(line: 5, column: 16, root: root),
                    Self.entry(line: 7, column: 13, root: root),
                    Self.entry(line: 8, column: 13, root: root)
                ])

                let keys = mapped.records.map(\.key)
                #expect(Self.bytes(keys) == Self.bytes([Self.make(listing.first), Self.make(listing.second)]))
                #expect(mapped.attachments.map(\.attachedTo) == [.type, .type])
                let owners = mapped.attachments.map(\.owner)
                #expect(Self.bytes(owners) == Self.bytes(["Lib::" + listing.first, "Lib::" + listing.second]))
            }
        }
    }

    @Test("the rows read records back by key, attachments by kind then owner, in NFC bytes")
    func readBack() throws {
        let sample = try IndexStoreSamples.build()
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let types = listed.map { name in
                    BuildAttachment(owner: "Lib::" + name, attachedTo: .type, milliseconds: 1, slowestExpression: nil)
                }
                let whole = BuildAttachment(
                    owner: Self.file,
                    attachedTo: .file,
                    milliseconds: 1,
                    slowestExpression: nil
                )
                let records = listed.map { name in
                    BuildRecordTiming(key: Self.make(name), milliseconds: 1, slowestExpression: nil)
                }
                let report = BuildReport(
                    complete: sample.complete,
                    records: records,
                    attachments: types + [whole],
                    unmapped: sample.unmapped,
                    dropped: sample.dropped,
                    totals: sample.totals,
                    changedFiles: sample.changedFiles,
                    unparsedTimingLines: sample.unparsedTimingLines,
                    escapedLines: sample.escapedLines,
                    otherWarningLines: sample.otherWarningLines,
                    warningsDropped: sample.warningsDropped,
                    warningsUnmapped: sample.warningsUnmapped,
                    pluginWarnings: sample.pluginWarnings
                )

                let read = BuildRows.normalized(report)

                let keys = read.records.map(\.key)
                #expect(Self.bytes(keys) == Self.bytes([Self.make(listing.first), Self.make(listing.second)]))
                #expect(read.attachments.map(\.attachedTo) == [.file, .type, .type])
                let owners = read.attachments.map(\.owner)
                let expected = [Self.file, "Lib::" + listing.first, "Lib::" + listing.second]
                #expect(Self.bytes(owners) == Self.bytes(expected))
            }
        }
    }

    @Test("warnings at one place are listed by rule, then message, by their UTF-8 bytes, whatever order they come in")
    func warnings() throws {
        let library = try TimingFigureTests.Library(TemporaryPackage([Self.file: "public func value() -> Int { 1 }\n"]))
        defer { library.package.remove() }
        let root = library.root
        let reader = WarningReader(
            measured: library.measured,
            targets: [],
            root: root,
            build: root + "/.swiftstats/index-build",
            changedFiles: []
        )
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let byRule = reader.read(listed.map { Self.warning(root: root, identifier: $0, message: "a warning") })
                let byMessage = reader.read(listed.map { Self.warning(root: root, identifier: nil, message: $0) })

                let first = Self.bytes([listing.first, listing.second])
                #expect(Self.bytes(byRule.findings.map(\.rule)) == first)
                #expect(Self.bytes(byMessage.findings.map(\.message)) == first)
                #expect(byMessage.findings.map(\.rule) == [WarningReader.unidentified, WarningReader.unidentified])
            }
        }
    }

    @Test("two targets sharing a C99 module name are named in NFC bytes, whatever order the describe lists them in")
    func moduleClash() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let targets = listed.map { name in
                    DescribedTarget(
                        name: name,
                        type: "library",
                        moduleType: "SwiftTarget",
                        path: "Sources/\(name)",
                        sources: [],
                        c99name: "Shared"
                    )
                }
                let package = DescribedPackage(name: "Clash", targets: targets)

                var reason = ""
                do {
                    _ = try BuildSession.moduleMap(of: package)
                } catch let failure as CoverageFailure {
                    reason = failure.description
                } catch {
                    Issue.record("unexpected error \(error)")
                }

                #expect(Self.bytes([reason]) == Self.bytes([
                    "targets \(listing.first) and \(listing.second) share the module name Shared"
                ]))
            }
        }
    }

    /// Scanned paths end in `.swift`, past which `String <` already
    /// agrees, so the files here have no extension. A file the build
    /// can't read is one that changed.
    @Test("changed files are listed, and named in the warning, by path in NFC bytes, whatever order the scan gives")
    func changedFiles() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let added = listed.map { name in
                    FileRecord(
                        path: "Sources/IndexCore/" + name,
                        module: "IndexCore",
                        lines: 1,
                        strippedLines: 1,
                        generated: false,
                        sha256: "absent"
                    )
                }
                let paths = ["Sources/IndexCore/" + listing.first, "Sources/IndexCore/" + listing.second]

                let check = { (outcome: BuildHarness.Outcome) in
                    #expect(Self.bytes(outcome.run.products?.changedFiles ?? []) == Self.bytes(paths))
                    #expect(Self.bytes(outcome.run.warnings.map(\.message)) == Self.bytes([
                        "build: 2 files changed during the scan; their records get no USR, timing, warnings or "
                            + "dead-code mapping: \(paths.joined(separator: ", "))"
                    ]))
                }

                try BuildHarness.run(
                    try FakeToolchain.recordedBuild(),
                    linked: false,
                    prepare: { _ in /* Nothing to prepare. */ },
                    adding: added,
                    check: check
                )
            }
        }
    }
}
