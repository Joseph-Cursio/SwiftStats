//
//  SignalNFCOrderTests.swift
//  SwiftStatsCoreTests
//
//  Signals compare texts in NFC by their bytes (decided 2026-12-08): a
//  sort key's text fields, the least covered and least killed copy that
//  names an uneven clone item, the pair that places an unchecked-laws
//  item, the marker that places a risky + untested item with no function
//  row, and a best property-test target's suggestions and partners. Each
//  example lists both pairs of `NFCPairs` both ways round and compares
//  UTF-8 bytes. A respelled prefix shows an order that followed the
//  listing; the Hangul pair shows `String <`'s wrong way round. Paths
//  ending in `.swift` hide the respelled prefix, so files are given as
//  the bare texts.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The signals' text orders, in NFC.
@Suite("Signal orders in NFC")
struct SignalNFCOrderTests {
    private typealias Harness = PropertyTargetHarness
    private typealias Samples = PropertyTargetSamples

    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// A clone copy in `file` on lines 1 to 2.
    private static func instance(in file: String) -> CloneInstance {
        CloneInstance(
            file: file,
            range: SourceSpan(start: SourcePosition(line: 1, column: 1), end: SourcePosition(line: 2, column: 2)),
            strippedLines: 2,
            containing: nil,
            wholes: []
        )
    }

    /// A subtree class of `instances`.
    private static func cloneClass(_ instances: [CloneInstance]) -> CloneClass {
        CloneClass(
            ordinal: 1,
            pass: .subtree,
            exact: false,
            mass: 10,
            similarity: nil,
            lineSpan: 2,
            fingerprint: "f",
            instances: instances
        )
    }

    /// An unchecked pair of `Lib::T` with a hand-written witness, declared
    /// in `file` on line 1.
    private static func pair(_ protocolName: String, in file: String) -> LawCheck {
        LawCheck(
            type: "Lib::T",
            protocolName: protocolName,
            provenance: .declared,
            implementation: .custom,
            state: .unchecked,
            evidence: nil,
            file: file,
            line: 1,
            generated: false
        )
    }

    /// A snapshot holding only `lawChecks`.
    private static func snapshot(lawChecks: [LawCheck]) -> StoredSnapshot {
        StoredSnapshot(
            id: 1,
            info: SnapshotInfo(
                package: "Probe",
                git: SnapshotHarness.git(commit: "c1"),
                date: "2026-12-08T00:00:00Z",
                toolchain: SnapshotHarness.toolchain,
                collectors: []
            ),
            reportSchemaVersion: ScanReport.currentSchemaVersion,
            functions: [],
            findings: [],
            rollups: [],
            history: nil,
            familyHistory: [],
            scanFacts: nil,
            candidates: [],
            lawChecks: lawChecks,
            cloneClasses: [],
            historyCommits: [],
            familyChanges: [],
            couplingPairs: [],
            coverage: nil,
            mutation: nil,
            index: nil,
            build: nil,
            deadCode: nil,
            executableTargets: [],
            syntaxCoupling: nil
        )
    }

    /// A force unwrap SwiftProjectLint found on `line` of `file`, in the
    /// type `Lib::T`.
    private static func marker(in file: String, line: Int) throws -> RiskMarker {
        let row = FindingRow(
            snapshotId: 1,
            tool: "swiftprojectlint",
            rule: "forceUnwrap",
            kind: .defect,
            severity: "warning",
            message: "m",
            file: file,
            line: line,
            column: nil,
            attachedTo: .type,
            owner: "Lib::T"
        )
        return try #require(RiskMarker(row))
    }

    /// `text` as an SQLite text literal of its UTF-8 bytes, so its spelling
    /// reaches the store as it is.
    private static func literal(_ text: String) -> String {
        "CAST(X'" + text.utf8.map { String(format: "%02X", $0) }.joined() + "' AS TEXT)"
    }

    @Test("the default sort key orders subjects, then files, in NFC by their bytes")
    func sortKey() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let bySubject = listed.map { text in
                    SignalScore(SignalItem.Draft(subject: text, file: "A.swift", line: 1), score: 5)
                }
                let byFile = listed.map { text in
                    SignalScore(SignalItem.Draft(subject: "Lib::func f()", file: text, line: 1), score: 5)
                }
                let computation = { (scored: [SignalScore]) in
                    SignalComputation(rule: "rule", candidates: scored.count, scored: scored)
                }

                let subjects = SignalEngine.result(.safeToLeave, computation(bySubject), thresholds: SignalThresholds())
                let files = SignalEngine.result(.safeToLeave, computation(byFile), thresholds: SignalThresholds())

                #expect(Self.bytes(subjects.items.map(\.subject)) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(files.items.map(\.file)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("of poorly covered or poorly tested copies tied but for their files, the first file in NFC names the item")
    func leastCopy() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let instances = listed.map(Self.instance(in:))
                let measured = instances.map { instance in
                    MeasuredCopy(
                        instance: instance,
                        tally: CoverageTally(covered: 0, total: 2),
                        uncovered: [1, 2],
                        family: instance.file,
                        inStartedPrograms: nil
                    )
                }
                let tested = instances.map { MutationCopy(instance: $0, mutants: [], family: $0.file) }

                let covered = UnevenMember(cloneClass: Self.cloneClass(instances), copies: measured, poor: measured)
                let killed = UnevenMutationMember(cloneClass: Self.cloneClass(instances), copies: tested, poor: tested)

                #expect(Self.bytes([covered.leastCovered.file]) == Self.bytes([listing.first]))
                #expect(Self.bytes([killed.leastKilled.file]) == Self.bytes([listing.first]))
            }
        }
    }

    @Test("an unchecked-laws item is placed at its type's first pair by file in NFC")
    func uncheckedLawsSite() {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let checks = zip(["Equatable", "Hashable"], listed).map { Self.pair($0, in: $1) }
                let computation = UncheckedLaws.compute(Self.snapshot(lawChecks: checks))

                let result = SignalEngine.result(.uncheckedLaws, computation, thresholds: SignalThresholds())

                #expect(Self.bytes(result.items.map(\.file)) == Self.bytes([listing.first]))
                #expect(result.items.map(\.laws?.protocols) == [["Equatable", "Hashable"]])
            }
        }
    }

    @Test("a risky + untested subject with no function row is placed at its first marker by file in NFC, then line")
    func riskyFirstMarker() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                // The second file's marker is on an earlier line: the file decides first.
                let markers = try listed.map { file in
                    try Self.marker(in: file, line: file == listing.first ? 9 : 1)
                }

                let first = try #require(RiskyUntested.firstMarker(markers))

                #expect(Self.bytes([first.file]) == Self.bytes([listing.first]))
            }
        }
    }

    /// A1 and A2, `encoded`'s round trips, are given one score and
    /// identities from a pair, and partners renamed from `halved` and
    /// `built` to the pair's texts, in each listing.
    @Test("a best property-test target lists suggestions tied on score by identity, and partners by key, in NFC")
    func bestPropertyTarget() throws {
        for listing in M4OrderTests.listings {
            for listed in listing.listed {
                let directory = try SnapshotHarness.temporaryDirectory("SignalNFCOrder")
                defer { try? FileManager.default.removeItem(at: directory) }
                let url = directory.appendingPathComponent("stats.sqlite")
                let store = try SnapshotStore(at: url)
                let stored = try Harness.stored(Samples.setup { $0.store = store })
                let statements = [
                    "UPDATE function SET \"key\" = \(Self.literal(listed[0])) WHERE \"key\" = '\(Samples.halved)'",
                    "UPDATE function SET \"key\" = \(Self.literal(listed[1])) WHERE \"key\" = '\(Samples.built)'",
                    "UPDATE propertyCandidate SET score = 50, identity = \(Self.literal(listed[0])), "
                        + "partnerKey = \(Self.literal(listed[0])) WHERE identity = '0x00000000000000A1'",
                    "UPDATE propertyCandidate SET score = 50, identity = \(Self.literal(listed[1])), "
                        + "partnerKey = \(Self.literal(listed[1])) WHERE identity = '0x00000000000000A2'"
                ]
                try SnapshotHarness.sqlite(url, statements.joined(separator: "; "))
                let reloaded = try store.load(id: stored.id)

                let signal = try MutationSignalHarness.signal(.bestPropertyTarget, of: reloaded)
                let target = try #require(signal.items.first { $0.subject == Samples.encoded }?.propertyTarget)

                #expect(Self.bytes(target.suggestions.map(\.identity)) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(target.partners.map(\.key)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }
}
