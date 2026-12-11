//
//  IndexOrderTests.swift
//  SwiftStatsCoreTests
//
//  The index's lists compare texts in NFC by their bytes (decided
//  2026-12-08): the USR join's disagreements, its definitions with no
//  record and its collisions, the classed units and the hashed files, as
//  the collector writes them and as `IndexRows` reads them back. Each
//  example lists both pairs of `NFCPairs` both ways round, and a pair code
//  point order gets wrong (`"\u{E9}"` before `"e\u{301}z"`, whose NFC it
//  begins), and compares UTF-8 bytes. The join's innermost record breaks a
//  key tie in NFC bytes too, as placement does. The other orders that
//  decide a result use code point order: `IndexOrderTests+CodePoint`.
//

@testable import SwiftStatsCore
import Testing

/// The index's lists, in NFC.
@Suite("Index orders")
struct IndexOrderTests {
    /// Each pair of `NFCPairs`, then a pair code point order puts the
    /// other way round, the first of each first in NFC-byte order.
    static var listings: [M4OrderTests.Listing] {
        M4OrderTests.listings + [M4OrderTests.Listing(first: "\u{E9}", second: "e\u{301}z")]
    }

    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// The file in the library named `name`, with no extension, so the
    /// name ends the path.
    static func file(_ name: String) -> String {
        "Sources/Lib/" + name
    }

    /// A free function's definition of `usr` at `line`, column 1.
    private static func free(_ usr: String, line: Int) -> IndexOccurrenceFact {
        USRJoinRuleTests.definition(
            usr,
            at: (line: line, column: 1),
            kind: IndexSymbolKind.function,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )
    }

    /// A production function record keyed `key` in `file` over lines
    /// `first` to `last`.
    private static func function(_ key: String, in file: String, lines first: Int, _ last: Int) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: "Lib",
            kind: .function,
            name: "f",
            accessorKind: nil,
            file: file,
            range: USRJoinRuleTests.span((first, 1), (last, 2)),
            strippedLines: last - first + 1,
            bodyLines: 1,
            parameterCount: 0,
            isDocumented: false,
            isAsync: false,
            bodyHash: "0a0a0a0a0a0a0a0a",
            parentKey: nil,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }

    /// A snapshot of one kept unit per file of `filed`, each naming one
    /// record of that file holding the file's occurrences.
    private static func snapshot(_ filed: [(file: String, occurrences: [IndexOccurrenceFact])]) -> IndexSnapshot {
        USRJoinRuleTests.snapshot(
            units: filed.enumerated().map { offset, entry in (entry.file, ["R\(offset)"]) },
            records: filed.enumerated().map { offset, entry in
                IndexSnapshot.Record(name: "R\(offset)", path: entry.file, occurrences: entry.occurrences)
            }
        )
    }

    @Test("of two records over one range, the innermost is the one whose key comes first in NFC bytes")
    func innermostKey() {
        let span = USRJoinRuleTests.span((2, 1), (4, 2))
        for listing in Self.listings {
            for listed in listing.listed {
                let records = listed.map { USRJoinRuleTests.function("Lib::" + $0, span) }
                let join = USRJoin(
                    snapshot: Self.snapshot([(USRJoinRuleTests.file, [Self.free("s:f", line: 3)])]),
                    records: records,
                    files: [USRJoinRuleTests.file],
                    changedFiles: []
                )

                let innermost = USRJoin.innermost(of: records, holding: SourcePosition(line: 3, column: 1))

                #expect(Self.bytes([innermost?.key ?? ""]) == Self.bytes(["Lib::" + listing.first]))
                #expect(Self.bytes(Array(join.primary.keys)) == Self.bytes(["Lib::" + listing.first]))
            }
        }
    }

    @Test("definitions with no record are listed by file, then USR, in NFC bytes, whichever is read first")
    func withoutRecord() {
        for listing in Self.listings {
            for listed in listing.listed {
                let byFile = USRJoin(
                    snapshot: Self.snapshot(listed.map { (Self.file($0), [Self.free("s:f", line: 1)]) }),
                    records: [],
                    files: Set(listed.map(Self.file)),
                    changedFiles: []
                )
                let byUSR = USRJoin(
                    snapshot: Self.snapshot([(USRJoinRuleTests.file, listed.map { Self.free("s:" + $0, line: 1) })]),
                    records: [],
                    files: [USRJoinRuleTests.file],
                    changedFiles: []
                )

                #expect(Self.bytes(byFile.withoutRecord.map(\.file)) == Self.bytes([
                    Self.file(listing.first), Self.file(listing.second)
                ]))
                #expect(Self.bytes(byUSR.withoutRecord.map { $0.usr ?? "" }) == Self.bytes([
                    "s:" + listing.first, "s:" + listing.second
                ]))
            }
        }
    }

    @Test("""
        records of several USRs are listed by key, then USR, and USRs on several records by key, then USR, keys and \
        USRs in NFC bytes, whichever comes first
        """)
    func disagreements() {
        for listing in Self.listings {
            let keys = ["Lib::" + listing.first, "Lib::" + listing.second]
            let usrs = ["s:" + listing.first, "s:" + listing.second]
            for listed in listing.listed {
                // Two records, each holding both USRs: each record has
                // several USRs, and each USR is on several records.
                let lines = [1, 5]
                let records = listed.map { text in
                    let line = lines[text == listing.first ? 0 : 1]
                    return Self.function("Lib::" + text, in: USRJoinRuleTests.file, lines: line, line + 2)
                }
                let occurrences = listed.reversed().flatMap { record in
                    let line = lines[record == listing.first ? 0 : 1] + 1
                    return listed.map { Self.free("s:" + $0, line: line) }
                }

                let join = USRJoin(
                    snapshot: Self.snapshot([(USRJoinRuleTests.file, occurrences)]),
                    records: records,
                    files: [USRJoinRuleTests.file],
                    changedFiles: []
                )

                #expect(join.disagreements.map(\.kind) == Array(repeating: .severalUSRs, count: 4)
                    + Array(repeating: .sharedUSR, count: 4))
                let listedKeys = join.disagreements.map { $0.key ?? "" }
                let listedUSRs = join.disagreements.map { $0.usr ?? "" }
                let byKey = keys.flatMap { [$0, $0] }
                #expect(Self.bytes(listedKeys) == Self.bytes(byKey + byKey))
                #expect(Self.bytes(listedUSRs) == Self.bytes(usrs + usrs + usrs + usrs))
            }
        }
    }

    @Test("collisions are listed by collided key, then key, in NFC bytes, whichever is warned about first")
    func collisions() {
        for listing in Self.listings {
            for listed in listing.listed {
                // Two collided keys, each on a record in each of two files.
                let originals = listed.map { "Lib::" + $0 }
                var records: [FunctionRecord] = []
                var filed: [(file: String, occurrences: [IndexOccurrenceFact])] = []
                for name in listed {
                    let file = Self.file(name)
                    records += originals.enumerated().map { offset, original in
                        Self.function(original + " @ " + file, in: file, lines: 4 * offset + 1, 4 * offset + 3)
                    }
                    filed.append((file, originals.indices.map { Self.free("s:\(name)\($0)", line: 4 * $0 + 2) }))
                }
                let join = USRJoin(
                    snapshot: Self.snapshot(filed),
                    records: records,
                    files: Set(listed.map(Self.file)),
                    changedFiles: []
                )
                let warnings = originals.map { original in
                    ScanWarning(file: nil, message: KeyCollisions.warningLead + original)
                }

                let collided = join.collisions(records: records, warnings: warnings)

                let expected = [listing.first, listing.second].flatMap { original in
                    [listing.first, listing.second].map { "Lib::" + original + " @ " + Self.file($0) }
                }
                #expect(Self.bytes(collided.map { $0.key ?? "" }) == Self.bytes(expected))
            }
        }
    }

    @Test("the classed units are listed by name in NFC bytes, whichever the store lists first")
    func units() throws {
        let harness = try IndexWalkHarness.stale()
        defer { harness.remove() }
        let ring = try harness.unit("Ring.o-2RAFKBSY9VGN2")
        for listing in Self.listings {
            for listed in listing.listed {
                let names = listed.map { "Ring.o-" + $0 }

                let classed = try harness.filter.classify(harness.units + names.map { ring.named($0) })

                let injected = classed.map(\.unit.name).filter { name in
                    names.contains { $0.utf8.elementsEqual(name.utf8) }
                }
                #expect(Self.bytes(injected) == Self.bytes(["Ring.o-" + listing.first, "Ring.o-" + listing.second]))
            }
        }
    }

    @Test("the hashed files are listed by path in NFC bytes, each with its hash")
    func hashedFiles() {
        for listing in Self.listings {
            for listed in listing.listed {
                let paths = listed.map(Self.file)
                let hashes = Dictionary(uniqueKeysWithValues: paths.map { ($0, "hash of " + $0) })

                let files = IndexAdapter.hashedFiles(paths, hashes: hashes)

                let expected = [Self.file(listing.first), Self.file(listing.second)]
                #expect(Self.bytes(files.map(\.path)) == Self.bytes(expected))
                #expect(Self.bytes(files.map { $0.sha256 ?? "" }) == Self.bytes(expected.map { "hash of " + $0 }))
            }
        }
    }

    @Test("the rows read units back by name and files by path in NFC bytes, whichever order they were written in")
    func readBack() throws {
        let shell = try IndexStoreSamples.index(records: [])
        for listing in Self.listings {
            for listed in listing.listed {
                let units = listed.map { name in
                    IndexUnitRow(
                        name: "Ring.o-" + name,
                        target: "Lib",
                        mainFile: Self.file(name),
                        triple: "arm64-apple-macosx14.0",
                        unitClass: .kept
                    )
                }
                let report = shell.with(
                    units: units,
                    files: listed.map { IndexFileHash(path: Self.file($0), sha256: nil) }
                )

                let normalized = IndexRows.normalized(report)

                #expect(Self.bytes(normalized.store.units.map(\.name)) == Self.bytes([
                    "Ring.o-" + listing.first, "Ring.o-" + listing.second
                ]))
                #expect(Self.bytes(normalized.files.map(\.path)) == Self.bytes([
                    Self.file(listing.first), Self.file(listing.second)
                ]))
            }
        }
    }
}

private extension IndexReport {
    /// The report with its store listing `units` and with `files`.
    func with(units: [IndexUnitRow], files: [IndexFileHash]) -> IndexReport {
        IndexReport(
            store: IndexStoreSummary(
                layout: store.layout,
                counts: store.counts,
                records: store.records,
                occurrences: store.occurrences,
                units: units
            ),
            libraryModules: libraryModules,
            records: records,
            definitions: definitions,
            disagreements: disagreements,
            withoutRecord: withoutRecord,
            collisions: collisions,
            moduleEdges: moduleEdges,
            types: types,
            familyReferences: familyReferences,
            familyTypeReferences: familyTypeReferences,
            files: files,
            edgeLists: edgeLists
        )
    }
}
