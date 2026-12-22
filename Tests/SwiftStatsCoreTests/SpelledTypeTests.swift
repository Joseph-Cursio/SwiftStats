//
//  SpelledTypeTests.swift
//  SwiftStatsCoreTests
//
//  Two types of one target whose names differ only in how an accent is
//  encoded are two types to Swift, so what is nested in one isn't nested in
//  the other: their edges, their cycle, a function's references to both,
//  their dead lines and their functions' owners are each type's own
//  (issue 77). Two Objective-C classes named so have one USR as `String`
//  reads it and stay one type.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Two types whose names `String`'s `==` reads as equal.
@Suite("Types whose names differ only in Unicode form")
struct SpelledTypeTests {
    /// The lines of `SpelledTypes`' two structs, 4 and 7, and of the one
    /// function extending the second.
    private static let deadLines = 12
    /// `Écho` in NFC, then in NFD; and the other way round.
    static let orders = [
        [SpelledFacts.composed, SpelledFacts.decomposed], [SpelledFacts.decomposed, SpelledFacts.composed]
    ]
    /// Two Objective-C classes' names, `Ếo` in one scalar for `Ế` and in
    /// two; and the other way round.
    static let classOrders = [["\u{1EBE}o", "\u{CA}\u{301}o"], ["\u{CA}\u{301}o", "\u{1EBE}o"]]
    /// `Ếo` in three scalars for `Ế`, a struct's name.
    static let structName = "E\u{302}\u{301}o"

    /// `text` with every scalar that isn't ASCII escaped, to tell two
    /// spellings apart.
    private static func escaped(_ text: String) -> String {
        text.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    }

    /// The identity of `path` in `Lib`.
    private static func identity(_ path: String) -> TypeIdentity {
        TypeIdentity(module: "Lib", typePath: path, typeFile: "")
    }

    /// An explicit definition of `usr`, of index kind `kind`, a child of
    /// the struct `parent` when given.
    private static func definition(
        _ usr: String,
        _ kind: Int,
        line: Int,
        column: Int,
        parent: String? = nil
    ) -> IndexOccurrenceFact {
        let childOf = IndexSymbolKind.RelationRole.childOf
        let relations = parent.map { parent in
            [
                IndexOccurrenceFact.Relation(
                    roles: childOf,
                    usr: parent,
                    name: parent,
                    kind: IndexSymbolKind.struct,
                    subkind: IndexSymbolKind.Subkind.plain,
                    properties: 0
                )
            ]
        }
        return IndexOccurrenceFact(
            line: line,
            column: column,
            roles: IndexSymbolKind.Role.definition | (parent == nil ? 0 : childOf),
            usr: usr,
            name: usr,
            kind: kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: relations ?? []
        )
    }

    /// The index of one unit of `Lib` for each file of `occurrences`.
    private static func snapshot(_ occurrences: [String: [IndexOccurrenceFact]]) -> IndexSnapshot {
        IndexSnapshot(
            units: occurrences.keys.sorted().map(SpelledTypes.unit),
            records: occurrences.map { IndexSnapshot.Record(name: $0.key, path: $0.key, occurrences: $0.value) }
        )
    }

    /// The owners `definitions` give in `file` of `Lib`, whose type records
    /// are `records`.
    private static func ownership(
        _ definitions: [IndexOccurrenceFact],
        in file: String,
        records: [TypeRecord]
    ) -> TypeOwnership {
        TypeOwnership(
            facts: OccurrenceFacts(occurrences: [file: definitions], targets: [file: "Lib"], joinable: [file]),
            records: records,
            fileScopedTypes: [:],
            testModules: [],
            joinable: [file]
        )
    }

    @Test("""
        a type is nested in the type its path begins with byte for byte, and is the type spelled so
        """, arguments: orders)
    func identities(names: [String]) {
        let (one, other) = (Self.identity(names[0]), Self.identity(names[1]))
        let deep = Self.identity(names[1] + ".Deep")

        #expect(deep.isNested(in: other))
        #expect(deep.isNested(in: one) == false)
        #expect(one.isSameType(as: one))
        #expect(one.isSameType(as: other) == false)
        #expect(deep.isNested(in: deep) == false)
    }

    @Test("""
        each names the other's type: both edges count, none is nested, and the two make a cycle
        """, arguments: orders)
    func edgesAndCycle(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let coupling = try library.coupling
        let edges = coupling.typeEdges.rows.compactMap { row -> String? in
            guard case let .owner(usr, _) = row.from, row.mask.contains(.edge) else {
                return nil
            }
            return usr + " " + row.toUsr
        }

        #expect(Set(edges) == [
            SpelledTypes.first + " " + SpelledTypes.second, SpelledTypes.first + " " + SpelledTypes.deep,
            SpelledTypes.deep + " " + SpelledTypes.first
        ])
        #expect(coupling.typeEdges.rows.contains { $0.mask.contains(.nested) } == false)
        #expect(coupling.typeEdges.siteNotFound == 0)
        let cycles = Dictionary(uniqueKeysWithValues: coupling.types.map { ($0.usr, $0.cycle) })
        #expect(cycles == [SpelledTypes.first: 1, SpelledTypes.deep: 1, SpelledTypes.second: nil])
    }

    @Test("""
        a function naming both has a reference to each, in the coupling and read back from a store
        """, arguments: orders)
    func familyReferences(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let references = try library.coupling.familyTypeReferences

        let expected = [SpelledFacts.decomposed, SpelledFacts.composed].map(Self.escaped)
        #expect(references.map { Self.escaped($0.typePath) } == expected)
        #expect(Set(references).count == 2)
        #expect(references[0] != references[1])
        let rows = references.map { FamilyTypeReferenceRow($0, snapshotId: 1).reference }
        #expect(rows == references)
    }

    @Test("""
        both unused: each covers its own functions, the nested type's go with the type it is in, and every line \
        of the two counts, with the index's owners and without
        """, arguments: orders)
    func deadCode(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let output = PeripheryOutput(version: "3.28.0", retained: [], entries: [
            try library.unused(SpelledTypes.first, ordinal: 1), try library.unused(SpelledTypes.second, ordinal: 2)
        ])

        for index in [try library.coupling.deadCode, nil] {
            let report = DeadCodeMapper(scan: library.scan, index: index).report(output)
            let named = Dictionary(uniqueKeysWithValues: library.scan.records.map { ($0.key, $0.name) })
            let covered = report.records.map { "\(named[$0.key] ?? $0.key) \($0.declaration)" }
            #expect(Set(covered) == ["one 1", "two 2", "three 2", "four 2"])
            #expect(report.deadLines["production"] == ["Lib": Self.deadLines], "with the index: \(index != nil)")
        }
    }

    @Test("""
        two Objective-C classes with one USR, their names' or one `@objc(Twin)` gives both, are one type, and \
        what is nested in either is nested in it; what is nested in a struct of a third spelling isn't
        """, arguments: classOrders, [false, true])
    func mergedClasses(names: [String], isRenamed: Bool) throws {
        let source = """
            @objc class \(names[0]) { struct Deep {} }
            @objc class \(names[1]) { struct Low {} }
            struct \(Self.structName) { struct Far {} }
            """
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let first = "c:@M@Lib@objc(cs)" + (isRenamed ? "Twin" : names[0])
        let second = "c:@M@Lib@objc(cs)" + (isRenamed ? "Twin" : names[1])
        let columns = names.map { "@objc class \($0) { struct ".utf8.count + 1 }
        let farColumn = "struct \(Self.structName) { struct ".utf8.count + 1
        let definitions = [
            Self.definition(first, IndexSymbolKind.class, line: 1, column: 13),
            Self.definition("s:3Lib4DeepV", IndexSymbolKind.struct, line: 1, column: columns[0]),
            Self.definition(second, IndexSymbolKind.class, line: 2, column: 13),
            Self.definition("s:3Lib3LowV", IndexSymbolKind.struct, line: 2, column: columns[1]),
            Self.definition("s:3Lib5OtherV", IndexSymbolKind.struct, line: 3, column: 8),
            Self.definition("s:3Lib5OtherV3FarV", IndexSymbolKind.struct, line: 3, column: farColumn)
        ]
        let ownership = Self.ownership(definitions, in: file, records: records)

        #expect(ownership.types.count == 5 && ownership.unplaced.isEmpty)
        #expect(ownership.isNested("s:3Lib4DeepV", first) && ownership.isNested(second, "s:3Lib4DeepV"))
        #expect(ownership.isNested("s:3Lib3LowV", first) && ownership.isNested(second, "s:3Lib3LowV"))
        #expect(ownership.isNested("s:3Lib5OtherV", first) == false)
        #expect(ownership.isNested("s:3Lib5OtherV3FarV", first) == false)
        #expect(ownership.isNested("s:3Lib5OtherV3FarV", "s:3Lib5OtherV"))
        #expect(ownership.isNested("s:3Lib4DeepV", "s:3Lib3LowV") == false)
    }

    @Test("""
        an unused Objective-C class that stands for two covers both classes' functions and those of a type nested \
        in the second, by USR and, for a function without one, by type path; not a struct's of a third spelling
        """, arguments: classOrders)
    func mergedDeadCode(names: [String]) throws {
        let source = """
            @objc class \(names[0]) { func one() {} }
            @objc class \(names[1]) { func two() {}
                struct Low { func three() {} } }
            struct \(Self.structName) { func four() {} }
            """
        let file = try #require(CollectorHarness.types(source).first?.file)
        let first = "c:@M@Lib@objc(cs)" + names[0]
        let second = "c:@M@Lib@objc(cs)" + names[1]
        let low = "s:3Lib3LowV"
        let definitions = [
            Self.definition(first, IndexSymbolKind.class, line: 1, column: 13),
            Self.definition(second, IndexSymbolKind.class, line: 2, column: 13),
            Self.definition(low, IndexSymbolKind.struct, line: 3, column: 12),
            Self.definition(low + "5threeyyF", IndexSymbolKind.instanceMethod, line: 3, column: 23, parent: low)
        ]
        let records = CollectorHarness.collect(source)
        let types = CollectorHarness.types(source)
        let snapshot = Self.snapshot([file: definitions])
        let ownership = Self.ownership(definitions, in: file, records: types)
        let join = USRJoin(snapshot: snapshot, records: records, files: [file], changedFiles: [])
        let scan = IndexAdapter.Scan(
            root: FileManager.default.temporaryDirectory,
            records: records,
            types: types,
            files: [],
            targets: [],
            topLevelLines: [:],
            fileScopedTypes: [:],
            warnings: []
        )
        let entry = SpelledTypes.unused(
            first,
            name: names[0],
            at: SourcePosition(line: 1, column: 13),
            of: file,
            ordinal: 1
        )
        let rules = DeadCodeRules(scan: scan, index: DeadCodeIndex(join: join, records: records, ownership: ownership))

        let named = Dictionary(uniqueKeysWithValues: records.map { ($0.key, $0.name) })
        #expect(join.primary.count == 1)
        #expect(Set(rules.cover(of: entry).keys.compactMap { named[$0] }) == ["one", "two", "three"])
    }
}
