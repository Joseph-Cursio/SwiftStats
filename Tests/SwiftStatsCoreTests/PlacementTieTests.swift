//
//  PlacementTieTests.swift
//  SwiftStatsCoreTests
//
//  Records or types of one range are told apart by key or name in NFC by
//  their bytes (decided 2026-12-08), wherever something is placed on the
//  innermost of them: `PositionPlacement` (coverage, mutation, timings,
//  outskirts), `FindingMapper`, `CloneMapper`'s `containing` record and
//  `CandidateMapper`'s getter of a computed property. Each example lists
//  both pairs of `NFCPairs` both ways round. A respelled prefix shows a
//  pick that followed the listing; the Hangul pair shows `String <`'s
//  wrong way round. No Swift source gives two such records one range, so
//  the records are made by hand.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Ties between records or types of one range, broken in NFC.
@Suite("Placement ties in NFC")
struct PlacementTieTests {
    /// A pair's records and types, listed in one order, and the owner
    /// text the first of the pair goes by.
    private struct Listing {
        /// The records.
        let records: [FunctionRecord]
        /// The types.
        let types: [TypeRecord]
        /// The owner text of the first of the pair.
        let owner: String
    }

    /// The file every record and type lies in.
    private static let file = FindingMapperTests.file
    /// The range both records of a pair share.
    private static let recordRange = FindingMapperTests.span((3, 5), (5, 6))
    /// The range both types of a pair share, around the records'.
    private static let typeRange = FindingMapperTests.span((1, 1), (7, 2))
    /// A position inside the records.
    private static let inRecord = SourcePosition(line: 4, column: 9)
    /// A position inside the types, outside the records.
    private static let inType = SourcePosition(line: 2, column: 5)

    /// Each pair as records keyed `Lib::<text>` and types named `<text>`,
    /// both listed in NFC-byte order and reversed.
    private static var listings: [Listing] {
        NFCPairs.pairs.flatMap { pair in
            let records = [pair.first, pair.second].map { FindingMapperTests.record("Lib::" + $0, range: recordRange) }
            let types = [pair.first, pair.second].map { FindingMapperTests.type($0, range: typeRange) }
            let owner = "Lib::" + pair.first
            return [
                Listing(records: records, types: types, owner: owner),
                Listing(records: records.reversed(), types: types.reversed(), owner: owner)
            ]
        }
    }

    /// The UTF-8 bytes of `text`, so two spellings never compare equal.
    private static func bytes(_ text: String?) -> [UInt8] {
        Array((text ?? "").utf8)
    }

    /// `record` as a getter.
    private static func getter(_ record: FunctionRecord) -> FunctionRecord {
        FunctionRecord(
            key: record.key,
            module: record.module,
            kind: .accessor,
            name: record.name,
            accessorKind: "get",
            file: record.file,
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

    @Test("PositionPlacement places on the record and the type whose key or name is first in NFC bytes")
    func positionPlacement() {
        for listing in Self.listings {
            let placement = PositionPlacement(
                records: listing.records,
                types: listing.types,
                topLevelLines: [:],
                fileScopedTypes: [:],
                roles: .every
            )

            let record = placement.place(at: Self.inRecord, end: nil, in: Self.file)
            let type = placement.place(at: Self.inType, end: nil, in: Self.file)
            let owner = placement.typeOwner(holding: Self.inType.line, in: Self.file)

            #expect(record == .record(listing.owner))
            #expect(type == .type(listing.owner))
            #expect(Self.bytes(owner) == Self.bytes(listing.owner))
        }
    }

    @Test("FindingMapper attaches to the record and the type whose key or name is first in NFC bytes")
    func findingMapper() {
        for listing in Self.listings {
            let mapper = FindingMapper(
                records: listing.records,
                types: listing.types,
                files: [Self.file],
                topLevelLines: [:],
                fileScopedTypes: [:]
            )

            let record = mapper.location(for: RawFinding.Place(file: Self.file, line: 4, column: 9))
            let type = mapper.location(for: RawFinding.Place(file: Self.file, line: 2, column: 5))

            #expect(record.attachedTo == .function && Self.bytes(record.owner) == Self.bytes(listing.owner))
            #expect(type.attachedTo == .type && Self.bytes(type.owner) == Self.bytes(listing.owner))
        }
    }

    @Test("a clone copy inside two records of one range is contained by the one whose key is first in NFC bytes")
    func cloneContaining() {
        let spans = [FindingMapperTests.span((4, 1), (4, 20)), FindingMapperTests.span((4, 21), (4, 30))]
        for listing in Self.listings {
            let mapping = CloneMapper(records: listing.records, parsed: [])
                .mapping(of: PlacementPBT.cloneRun(spans: spans.map { (Self.file, $0) }))
            let copies = PlacementPBT.copies(of: mapping)

            #expect(copies.count == spans.count)
            #expect(copies.allSatisfy { Self.bytes($0.containing) == Self.bytes(listing.owner) })
        }
    }

    @Test("a computed property's row maps to the getter whose key is first in NFC bytes, of two starting together")
    func candidateGetter() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftstats-no-package-\(UUID())")
        let getterRange = FindingMapperTests.span((3, 5), (3, 30))
        for pair in NFCPairs.pairs {
            let getters = [pair.first, pair.second].map { text in
                Self.getter(FindingMapperTests.record("Lib::" + text, range: getterRange))
            }
            for listed in [getters, getters.reversed()] {
                var measured = PackageScanner.measure([], root: root, configuration: SwiftStatsConfiguration())
                measured.records = listed
                let row = SwiftInferRow(
                    population: .algebraic,
                    identity: "0x01",
                    template: "idempotence",
                    tier: "Strong",
                    score: 80,
                    function: "twin",
                    typeName: nil,
                    location: Self.file + ":2",
                    isComputedProperty: true,
                    partner: nil,
                    blocker: nil,
                    subjectFingerprint: nil,
                    hasTypeShape: false,
                    fields: .object([:]),
                    target: "Lib"
                )
                let merged = MergedCandidates(
                    rows: [MergedCandidates.Row(row: row, identityCollision: false)],
                    duplicates: 0,
                    conflicts: 0,
                    collisions: 0
                )

                let candidates = CandidateMapper(measured: measured, testModules: [])
                    .candidates(of: merged) { _, candidate in candidate }

                let location = try #require(candidates.first?.location)
                #expect(location.attachedTo == .function)
                #expect(Self.bytes(location.owner) == Self.bytes("Lib::" + pair.first))
            }
        }
    }
}
