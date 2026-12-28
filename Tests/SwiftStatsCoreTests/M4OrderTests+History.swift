//
//  M4OrderTests+History.swift
//  SwiftStatsCoreTests
//
//  The candidates' and history's orders in NFC by their bytes (decided
//  2026-12-08): candidates by file and identity, the merge's identity,
//  location and target orders, the targets the tool runs on and the
//  options list, the families' histories by file and id, and change
//  coupling's first family and pair order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension M4OrderTests {
    /// The score every suggestion here has.
    private static let score = 80
    /// The range every family here spans.
    private static let familyRange = FindingMapperTests.span((1, 1), (1, 1))
    /// How many commits change each coupled pair together.
    private static let support = 3
    /// A family key after both texts of each pair in NFC-byte order.
    private static let lastKey = "Lib::var \u{FFFD}"

    /// A suggestion of `identity` at `location`, called `function`, from
    /// `target`, with `fields` as its other fields.
    private static func row(
        identity: String,
        location: String,
        function: String = "twin",
        target: String = "Lib",
        fields: JSONValue = .object([:])
    ) -> SwiftInferRow {
        SwiftInferRow(
            population: .algebraic,
            identity: identity,
            template: "idempotence",
            tier: "Strong",
            score: score,
            function: function,
            typeName: nil,
            location: location,
            isComputedProperty: false,
            partner: nil,
            blocker: nil,
            subjectFingerprint: nil,
            hasTypeShape: false,
            fields: fields,
            target: target
        )
    }

    /// The candidates `rows` give, merged and mapped onto no records.
    private static func candidates(_ rows: [SwiftInferRow]) -> [PropertyCandidate] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftstats-no-package-\(UUID())")
        let measured = PackageScanner.measure([], root: root, configuration: SwiftStatsConfiguration())
        return CandidateMapper(measured: measured, testModules: [])
            .candidates(of: CandidateMerge.merge(rows)) { _, candidate in candidate }
    }

    /// A production function keyed `key` in `file`.
    private static func family(_ key: String, file: String) -> FunctionRecord {
        let record = FindingMapperTests.record(key, range: familyRange)
        return FunctionRecord(
            key: record.key,
            module: record.module,
            kind: record.kind,
            name: record.name,
            accessorKind: record.accessorKind,
            file: file,
            range: record.range,
            strippedLines: record.strippedLines,
            bodyLines: record.bodyLines,
            parameterCount: record.parameterCount,
            isDocumented: record.isDocumented,
            isAsync: record.isAsync,
            bodyHash: record.bodyHash,
            parentKey: record.parentKey,
            ifConfig: record.ifConfig,
            role: record.role,
            access: record.access
        )
    }

    /// History's measures over `records`' families, listed in their
    /// order, each commit of `commits` changing the families keyed as it
    /// lists, newest first, every commit in the window.
    private static func measures(_ records: [FunctionRecord], commits: [Set<String>] = []) -> HistoryMeasures {
        let formed = FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) })
        let byRef = Dictionary(formed.map { (FamilyRef($0), $0) }) { first, _ in first }
        let families = records.compactMap { byRef[FamilyRef(id: $0.key, file: $0.file)] }
        let events = commits.map { changed in
            families.filter { changed.contains($0.id) }.map { family in
                HistoryEvent(old: FamilyRef(family), new: FamilyRef(family), changed: true, method: .key)
            }
        }
        let fact = CommitFacts(
            time: 0,
            inWindow: true,
            files: 1,
            sweepReason: nil,
            subjectMatchesFix: false,
            bodyMatchesFix: false,
            mergeMatchesFix: false,
            merge: nil,
            excludedSubject: false,
            excludedBody: false,
            isRevertCommit: false,
            testNames: []
        )
        return HistoryMeasures(
            chain: HistoryChain(seeds: families, scan: families, keysInFile: [:], events: events),
            facts: Array(repeating: fact, count: commits.count),
            anchor: 0,
            options: .standard,
            tests: TestNameMatcher(testFiles: []),
            generated: [],
            logOrdinals: [:]
        )
    }

    @Test("candidates are sorted by file, then identity, in NFC bytes")
    func candidateOrder() {
        for listing in Self.listings {
            for texts in listing.listed {
                let byFile = Self.candidates(texts.enumerated().map { offset, text in
                    Self.row(identity: "0x0\(offset)", location: text + ":3")
                })
                let byIdentity = Self.candidates(texts.map { text in
                    Self.row(identity: text, location: FindingMapperTests.file + ":3")
                })

                let expected = Self.bytes([listing.first, listing.second])
                #expect(Self.bytes(byFile.compactMap(\.location?.file)) == expected)
                #expect(Self.bytes(byIdentity.map(\.identity)) == expected)
            }
        }
    }

    @Test("the merge goes by identity and location in NFC bytes, which orders candidates with no file")
    func mergeOrder() {
        for listing in Self.listings {
            let expected = Self.bytes([listing.first, listing.second])
            for texts in listing.listed {
                let byIdentity = CandidateMerge.merge(texts.map { Self.row(identity: $0, location: "A:1") })
                let atLocations = texts.map { text in Self.row(identity: "0x01", location: text, function: text) }
                let byLocation = CandidateMerge.merge(atLocations)

                #expect(Self.bytes(byIdentity.rows.map(\.row.identity)) == expected)
                #expect(Self.bytes(byLocation.rows.map(\.row.location)) == expected)
                #expect(Self.bytes(Self.candidates(atLocations).map(\.function)) == expected)
            }
        }
    }

    @Test("of rows at one location, the merge keeps the first target's in NFC bytes")
    func mergeTarget() {
        for listing in Self.listings {
            for targets in listing.listed {
                let same = CandidateMerge.merge(targets.map { Self.row(identity: "0x01", location: "A:1", target: $0) })
                let differing = CandidateMerge.merge(targets.map { target in
                    let fields = JSONValue.object(["target": .string(target)])
                    return Self.row(identity: "0x01", location: "A:1", target: target, fields: fields)
                })

                #expect(same.duplicates == 1 && same.conflicts == 0)
                #expect(Self.bytes(same.rows.map(\.row.target)) == Self.bytes([listing.first]))
                #expect(differing.duplicates == 0 && differing.conflicts == 1)
                #expect(Self.bytes(differing.rows.map(\.row.target)) == Self.bytes([listing.first]))
            }
        }
    }

    @Test("the tool runs on targets by name in NFC bytes, and the options list skipped and indexed ones so")
    func candidateTargets() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("absent-\(UUID().uuidString)")
        for listing in Self.listings {
            for names in listing.listed {
                // A library and a plugin of each name: the pure functions read no package.
                let targets = ["library", "plugin"].flatMap { type in
                    names.map { TargetSummary(name: $0, type: type, isTest: false, path: "Sources", files: []) }
                }
                let options = SwiftInferPropertiesAdapter.options(root: root, targets: targets)

                let expected = Self.bytes([listing.first, listing.second])
                #expect(Self.bytes(SwiftInferPropertiesAdapter.indexed(targets).map(\.name)) == expected)
                let skipped = "skippedTargets: \(listing.first) (plugin), \(listing.second) (plugin)"
                #expect(Self.bytes([options.first ?? ""]) == Self.bytes([skipped]))
                let indexed = "targets: \(listing.first), \(listing.second)"
                #expect(Self.bytes([options.last ?? ""]) == Self.bytes([indexed]))
            }
        }
    }

    @Test("families' histories are sorted by file, then id, in NFC bytes")
    func historyFamilies() {
        for listing in Self.listings {
            let keys = ["Lib::var " + listing.first, "Lib::var " + listing.second]
            for texts in listing.listed {
                let byFile = Self.measures(texts.map { Self.family("Lib::func twin()", file: $0) }).families()
                let byID = Self.measures(texts.map { Self.family("Lib::var " + $0, file: FindingMapperTests.file) })
                    .families()

                #expect(Self.bytes(byFile.map(\.file)) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(byID.map(\.family)) == Self.bytes(keys))
            }
        }
    }

    @Test("a coupling pair's first family is the first by id in NFC bytes, and pairs follow their first families")
    func couplingOrder() throws {
        for listing in Self.listings {
            let keys = ["Lib::var " + listing.first, "Lib::var " + listing.second]
            for texts in listing.listed {
                let records = texts.map { Self.family("Lib::var " + $0, file: FindingMapperTests.file) }
                let together = Self.measures(records, commits: Array(repeating: Set(keys), count: Self.support))
                let apart = Self.measures(
                    records + [Self.family(Self.lastKey, file: FindingMapperTests.file)],
                    commits: Array(repeating: [keys[0], Self.lastKey], count: Self.support)
                        + Array(repeating: [keys[1], Self.lastKey], count: Self.support)
                )

                let pair = try #require(together.coupling(minimumSupport: Self.support).first)
                let pairs = apart.coupling(minimumSupport: Self.support)

                #expect(Self.bytes([pair.familyA, pair.familyB]) == Self.bytes(keys))
                #expect(Self.bytes(pairs.map(\.familyA)) == Self.bytes(keys))
                #expect(pairs.map(\.support) == [Self.support, Self.support])
            }
        }
    }
}
