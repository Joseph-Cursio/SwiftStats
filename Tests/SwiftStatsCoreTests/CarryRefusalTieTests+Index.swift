//
//  CarryRefusalTieTests+Index.swift
//  SwiftStatsCoreTests
//
//  Which key, family, type or path the index's carry refusal names, first
//  in NFC by its bytes: held results of the clean base of `IndexCarryBase`
//  with their records, types, files and index rows replaced, so each
//  example reaches the check it names. `HeldIndex.TypeSpan`'s order, which
//  picks the type named, is checked on its own for the module, which no
//  refusal names, and for a Hangul syllable spelled two ways.
//

@testable import SwiftStatsCore
import Testing

/// The index's carry refusals.
extension CarryRefusalTieTests {
    /// What the index's held results are replaced with.
    private struct Held {
        /// Each held record's place, by key.
        var records: [String: HeldIndex.Place] = [:]
        /// The held types.
        var types: [HeldIndex.TypeSpan] = []
        /// Each held file's hash, by path.
        var files: [String: String?] = [:]
        /// The held index rows.
        var index: IndexReport?
    }

    /// The file every held record and type lies in, unless named.
    private static let file = FindingMapperTests.file

    /// The clean base's held results, with `replaced`'s instead of its
    /// own, and the base's git state.
    private static func held(_ replaced: Held) throws -> (held: HeldIndex, git: GitState) {
        let base = try #require(try IndexCarryBase.all().first { $0.tree == .clean })
        let held = base.held
        let replacing = HeldIndex(
            git: held.git,
            build: held.build,
            readers: held.readers,
            collectedAt: held.collectedAt,
            buildReport: held.buildReport,
            typeCheckTotals: held.typeCheckTotals,
            index: replaced.index,
            deadCode: held.deadCode,
            findings: held.findings,
            warnings: held.warnings,
            records: replaced.records,
            types: replaced.types,
            files: replaced.files
        )
        return (replacing, base.scan.info.git)
    }

    /// The UTF-8 bytes of why `replaced` can't be carried onto `records`,
    /// `types` and `files`; empty when it can.
    private static func refusal(
        of replaced: Held,
        records: [FunctionRecord] = [],
        types: [TypeRecord] = [],
        files: [FileRecord] = []
    ) throws -> [UInt8] {
        let (held, git) = try held(replaced)
        return utf8(IndexCarry.refusal(of: held, git: git, records: records, types: types, files: files))
    }

    /// A struct of module `module` named `name` in `file`.
    private static func type(_ name: String, file: String, module: String = "Lib") -> TypeRecord {
        TypeRecord(
            module: module,
            kind: .structType,
            name: name,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            memberCount: 1,
            isLocal: false,
            ifConfig: nil,
            conformances: []
        )
    }

    /// A scanned file at `path`.
    private static func scanned(_ path: String) -> FileRecord {
        FileRecord(path: path, module: "Lib", lines: 1, strippedLines: 1, generated: false, sha256: "h")
    }

    /// The UTF-8 bytes of `text`, so two spellings never compare equal.
    private static func utf8(_ text: String?) -> [UInt8] {
        Array((text ?? "").utf8)
    }

    @Test("the index's refusal names the held key, the added key and the gone family first in NFC bytes")
    func indexKeys() throws {
        let index = try #require(try IndexCarryBase.all().first { $0.tree == .clean }?.held.index)
        for listing in Self.listings {
            let keys = listing.texts.map { "Lib::" + $0 }
            let first = "Lib::" + listing.first
            let places = keys.map { key in
                (key, HeldIndex.Place(file: Self.file, range: Self.range, family: key, typePath: nil, typeFile: nil))
            }
            let references = [IndexFamilyReference(fromFamily: keys[1], toFamily: keys[0], via: .direct)]
            let families = IndexCarryRulesTests.replacing(references: references, typeReferences: [], in: index)

            #expect(try Self.refusal(of: Held(records: Dictionary(uniqueKeysWithValues: places)))
                == Self.utf8("`\(first)` names no record now"))
            #expect(try Self.refusal(of: Held(), records: Self.records(listing.texts))
                == Self.utf8("`\(first)` has no index results"))
            #expect(try Self.refusal(of: Held(index: families)) == Self.utf8("family `\(first)` is gone now"))
        }
    }

    @Test("the index's refusal names the gone type and the added type of the first file, then name, in NFC bytes")
    func indexTypes() throws {
        for listing in Self.listings {
            let byName = (
                types: listing.texts.map { Self.type($0, file: Self.file) },
                named: "type `\(listing.first)` in `\(Self.file)`"
            )
            let byFile = (
                types: listing.texts.map { Self.type("Box", file: $0) },
                named: "type `Box` in `\(listing.first)`"
            )
            for (types, named) in [byName, byFile] {
                let held = Held(types: types.map(HeldIndex.TypeSpan.init))

                #expect(try Self.refusal(of: held) == Self.utf8(named + " is gone now"))
                #expect(try Self.refusal(of: Held(), types: types) == Self.utf8(named + " has no index results"))
            }
        }
    }

    @Test("the index's refusal names the added file and the gone file first in NFC bytes")
    func indexFiles() throws {
        for listing in Self.listings {
            let hashes = Dictionary(uniqueKeysWithValues: listing.texts.map { ($0, String?.some("h")) })

            #expect(try Self.refusal(of: Held(), files: listing.texts.map(Self.scanned))
                == Self.utf8("`\(listing.first)` is scanned now, but wasn't when the index was built"))
            #expect(try Self.refusal(of: Held(files: hashes)) == Self.utf8("`\(listing.first)` isn't scanned now"))
        }
    }

    @Test("""
        held types of one file, name and span order by module in NFC bytes, and a syllable spelled two ways is one \
        type, neither before the other
        """)
    func typeSpanOrder() {
        for pair in NFCPairs.pairs {
            let spans = [pair.first, pair.second].map { module in
                HeldIndex.TypeSpan(Self.type("Box", file: Self.file, module: module))
            }
            let expected = [Self.utf8(pair.first), Self.utf8(pair.second)]

            #expect(spans.sorted().map { Self.utf8($0.module) } == expected)
            #expect(spans.reversed().sorted().map { Self.utf8($0.module) } == expected)
        }
        let composed = HeldIndex.TypeSpan(Self.type("\u{AC01}", file: Self.file))
        let jamo = HeldIndex.TypeSpan(Self.type("\u{AC00}\u{11A8}", file: Self.file))
        #expect(composed == jamo && (composed < jamo) == false && (jamo < composed) == false)
    }
}
