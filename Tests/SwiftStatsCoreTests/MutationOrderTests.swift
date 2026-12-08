//
//  MutationOrderTests.swift
//  SwiftStatsCoreTests
//
//  A mutation report lists its files, suspect tests, records, killing
//  tests and attachments with paths, names, keys and owners in NFC by
//  their bytes (decided 2026-12-08), as the report is built and as
//  `MutationRows` reads it back; SwiftMutator's JSON report's suspect
//  tests, and a signal payload's killing tests and suspects, come in the
//  same order. Each example lists both pairs of `NFCPairs` both ways round
//  and compares UTF-8 bytes. A respelled prefix shows an order that
//  followed the listing; the Hangul pair shows `String <`'s wrong way
//  round. A tree's paths end in `.swift`, past which `String <` already
//  agrees, so files are given to the report directly. The copy's hash
//  check names the first scanned path that no longer holds the bytes the
//  scan read, in the same order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The mutation report's orders, in NFC.
@Suite("Mutation orders in NFC")
struct MutationOrderTests {
    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// A killed mutant of `Lib.swift` on `line`, placed on `place` with
    /// `owner`, whose kill names `killedBy`.
    private static func mutant(line: Int, place: MutationPlace, owner: String, killedBy: [String]) -> Mutant {
        Mutant(
            path: "Sources/Lib/Lib.swift",
            line: line,
            column: 5,
            occurrence: 0,
            operatorID: "ReplaceReturnValue",
            anchor: SourcePosition(line: line, column: 5),
            verdict: .killed,
            outcome: "failed",
            activated: JSONFlag(true),
            endedBy: "exited",
            exitStatus: 1,
            killedBy: killedBy,
            killedByComplete: JSONFlag(true),
            failedTestCount: killedBy.count,
            suspectOnly: JSONFlag(false),
            fileSHA256: "abc",
            before: "1",
            after: "0",
            description: "replaced the return value with 0",
            run: 0,
            session: 1,
            durationSeconds: 1,
            carried: false,
            reused: false,
            rerun: nil,
            place: place,
            owner: owner,
            reason: nil
        )
    }

    /// A tested file at `path`.
    private static func file(_ path: String) -> MutationFile {
        MutationFile(path: path, sha256: "abc", disposition: .tested, changedTest: false, run: 0)
    }

    /// A flaky suspect test of run 0 named `name`, in `file`.
    private static func suspect(_ name: String, file: String?) -> MutationSuspectTest {
        MutationSuspectTest(name: name, file: file, run: 0, why: .flaky, files: nil, filesWithKills: nil)
    }

    /// The report of `mutants`, with `files` and `suspectTests`, built as a
    /// scan builds it.
    private static func report(
        files: [MutationFile],
        suspectTests: [MutationSuspectTest],
        mutants: [Mutant]
    ) -> MutationReport {
        MutationReport(
            collectedAt: "2026-12-08T09:00:00.000Z",
            complete: true,
            listsNotCovered: true,
            mode: .full,
            base: nil,
            files: files,
            runs: [],
            suspectTests: suspectTests,
            mutants: mutants
        )
    }

    /// For each text of `listed` in turn: a record keyed after it, a type
    /// attachment owned by it, and a mutant of one shared record killed
    /// by it.
    private static func mutants(_ listed: [String]) -> [Mutant] {
        listed.enumerated().flatMap { offset, text in
            let line = offset * 3 + 1
            return [
                mutant(line: line, place: .record, owner: "Lib::" + text, killedBy: []),
                mutant(line: line + 1, place: .type, owner: text, killedBy: []),
                mutant(line: line + 2, place: .record, owner: "Lib::shared", killedBy: [text])
            ]
        }
    }

    @Test("a report lists records by key, killing tests and attachment owners in NFC bytes, in any order given")
    func recordsAndAttachments() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let built = Self.report(files: [], suspectTests: [], mutants: Self.mutants(listed))
                let pair = [listing.first, listing.second]
                let keys = built.records.map(\.key).filter { $0 != "Lib::shared" }
                #expect(Self.bytes(keys) == Self.bytes(pair.map { "Lib::" + $0 }))
                let shared = built.records.first { $0.key == "Lib::shared" }
                #expect(Self.bytes(shared?.killingTests ?? []) == Self.bytes(pair))
                #expect(Self.bytes(built.attachments.map(\.owner)) == Self.bytes(pair))
            }
        }
    }

    @Test("a report lists files by path in NFC bytes, in any order given")
    func files() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let built = Self.report(files: listed.map(Self.file), suspectTests: [], mutants: [])
                #expect(Self.bytes(built.files.map(\.path)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("a report lists suspect tests by run, then name, then file in NFC bytes, a test with no file first")
    func suspectTests() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let tests = listed.map { Self.suspect($0, file: nil) }
                    + listed.map { Self.suspect("same()", file: $0) }
                    + [Self.suspect("same()", file: nil)]
                let built = Self.report(files: [], suspectTests: tests, mutants: [])
                let named = built.suspectTests.filter { $0.name != "same()" }
                #expect(Self.bytes(named.map(\.name)) == Self.bytes([listing.first, listing.second]))
                let same = built.suspectTests.filter { $0.name == "same()" }
                #expect(same.first?.file == nil)
                #expect(Self.bytes(same.compactMap(\.file)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("the rows read a report back with files, suspect tests and records in NFC bytes")
    func readBack() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let held = Self.report(files: [], suspectTests: [], mutants: Self.mutants(listed))
                let given = MutationReport(
                    collectedAt: held.collectedAt,
                    complete: true,
                    listsNotCovered: true,
                    mode: .full,
                    base: nil,
                    files: listed.map(Self.file),
                    runs: [],
                    suspectTests: listed.map { Self.suspect($0, file: nil) },
                    mutants: held.mutants,
                    records: held.records.reversed(),
                    attachments: held.attachments.reversed(),
                    everyMutant: held.everyMutant,
                    dropped: held.dropped,
                    unmapped: held.unmapped
                )
                let read = MutationRows.normalized(given)
                let pair = [listing.first, listing.second]
                #expect(Self.bytes(read.files.map(\.path)) == Self.bytes(pair))
                #expect(Self.bytes(read.suspectTests.map(\.name)) == Self.bytes(pair))
                let keys = read.records.map(\.key).filter { $0 != "Lib::shared" }
                #expect(Self.bytes(keys) == Self.bytes(pair.map { "Lib::" + $0 }))
                #expect(Self.bytes(read.attachments.map(\.owner)) == Self.bytes(pair))
            }
        }
    }

    @Test("SwiftMutator's JSON report's suspect tests come by name, then file, in NFC bytes")
    func suspectReport() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let tests = listed.map { #"{"name":"\#($0)","suspect":true,"failedControlRuns":1}"# }
                    + listed.map { #"{"name":"same()","file":"\#($0)","suspect":true,"failedControlRuns":1}"# }
                    + [#"{"name":"same()","suspect":true,"failedControlRuns":1}"#]
                let summary = #"{"suspectsChecked":true,"filesWithKills":1,"tests":[\#(tests.joined(separator: ","))]}"#
                let data = Data(#"{"fileReports":[],"killingTestSummary":\#(summary)}"#.utf8)
                let report = try SuspectReport.decode(data)
                let named = report.suspectTests.filter { $0.name != "same()" }
                #expect(Self.bytes(named.map(\.name)) == Self.bytes([listing.first, listing.second]))
                let same = report.suspectTests.filter { $0.name == "same()" }
                #expect(same.first?.file == nil)
                #expect(Self.bytes(same.compactMap(\.file)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("the copy's hash check names the first changed scanned path in NFC bytes, in any order given")
    func hashCheck() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let scanned = Dictionary(uniqueKeysWithValues: listed.map { ($0, "abc") })
                let named = "\(listing.first) changed after the scan read it; scan again"
                do {
                    _ = try MutationWorkCopy.fixHashes(scanned, of: missing, in: missing)
                    Issue.record("the hash check passed with no files")
                } catch {
                    #expect(Self.bytes([error.description]) == Self.bytes([named]))
                }
            }
        }
    }

    @Test("a payload names its records' killing tests and their suspects in NFC bytes")
    func payload() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let planted = listed.map { name in
                    MutationSignalHarness.Planted(verdict: .killed, suspectOnly: JSONFlag(true), killedBy: [name])
                }
                let snapshot = try MutationSignalHarness.stored(
                    [MutationSignalHarness.covered(planted)],
                    MutationSignalHarness.Setup(suspects: listed.map { Self.suspect($0, file: nil) })
                )
                let mutation = try #require(snapshot.mutation?.report)
                let judge = MutationJudge(snapshot, mutation: mutation, coverage: nil)
                let payload = try #require(judge.payload(ofRecords: [MutationSignalHarness.key(0)]))
                let pair = [listing.first, listing.second]
                #expect(Self.bytes(payload.firstKillingTests) == Self.bytes(pair))
                #expect(Self.bytes(payload.suspects.map(\.name)) == Self.bytes(pair))
            }
        }
    }
}
