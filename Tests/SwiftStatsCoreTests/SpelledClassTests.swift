//
//  SpelledClassTests.swift
//  SwiftStatsCoreTests
//
//  Two Objective-C classes of one target whose names differ only in how an
//  accent is encoded: their USRs hold the names as written, so `String`'s
//  `==` reads them as equal, but they are two types (issue 71). Each has
//  its own nested types, referrers, edges, members' USRs and dead code.
//  Two that one `@objc(Twin)` names have one USR and are one type.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Two Objective-C classes whose USRs `String`'s `==` reads as equal.
@Suite("Objective-C classes whose names differ only in Unicode form")
struct SpelledClassTests {
    /// Two Objective-C classes' names, `Ếo` in one scalar for `Ế` and in
    /// two; and the other way round.
    static let classOrders = [["\u{1EBE}o", "\u{CA}\u{301}o"], ["\u{CA}\u{301}o", "\u{1EBE}o"]]
    /// `Ếo` in three scalars for `Ế`, a struct's name.
    static let structName = "E\u{302}\u{301}o"

    /// `text` with every scalar that isn't ASCII escaped.
    private static func escaped(_ text: String) -> String {
        SpelledTypeTests.escaped(text)
    }

    /// The USR of the Objective-C class `name` of `Lib`.
    private static func classUSR(_ name: String) -> SpelledName {
        SpelledName("c:@M@Lib@objc(cs)" + name)
    }

    /// Two Objective-C classes named `names` and a struct of a third
    /// spelling, a line and a nested struct each.
    private static func classSource(_ names: [String]) -> String {
        """
        @objc class \(names[0]) { struct Deep {} }
        @objc class \(names[1]) { struct Low {} }
        struct \(structName) { struct Far {} }
        """
    }

    /// The definitions of `classSource(_:)`'s types, the classes' USRs
    /// `usrs`.
    private static func classDefinitions(_ names: [String], usrs: [SpelledName]) -> [IndexOccurrenceFact] {
        let columns = names.map { "@objc class \($0) { struct ".utf8.count + 1 }
        let other = "s:3Lib5OtherV"
        let farColumn = "struct \(structName) { struct ".utf8.count + 1
        return [
            definition(usrs[0].text, names[0], IndexSymbolKind.class, line: 1, column: 13),
            definition(
                "s:3Lib4DeepV",
                "Deep",
                IndexSymbolKind.struct,
                line: 1,
                column: columns[0],
                parent: usrs[0].text
            ),
            definition(usrs[1].text, names[1], IndexSymbolKind.class, line: 2, column: 13),
            definition("s:3Lib3LowV", "Low", IndexSymbolKind.struct, line: 2, column: columns[1], parent: usrs[1].text),
            definition(other, structName, IndexSymbolKind.struct, line: 3, column: 8),
            definition(other + "3FarV", "Far", IndexSymbolKind.struct, line: 3, column: farColumn, parent: other)
        ]
    }

    /// An explicit definition of `usr`, named `name`, of index kind `kind`,
    /// a child of the struct `parent` when given.
    private static func definition(
        _ usr: String,
        _ name: String,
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
                    usr: SpelledName(parent),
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
            usr: SpelledName(usr),
            name: name,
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
        two Objective-C classes, and a struct of a third spelling, are three types, each holding what is nested in \
        it alone
        """, arguments: classOrders)
    func classes(names: [String]) throws {
        let source = Self.classSource(names)
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let (first, second) = (Self.classUSR(names[0]), Self.classUSR(names[1]))
        let ownership = Self.ownership(Self.classDefinitions(names, usrs: [first, second]), in: file, records: records)

        #expect(first.text == second.text && first != second)
        #expect(ownership.types.count == 6 && ownership.unplaced.isEmpty)
        let paths = [first, second, "s:3Lib5OtherV"].map { ownership.types[$0]?.identity.typePath ?? "" }
        #expect(paths.map(Self.escaped) == (names + [Self.structName]).map(Self.escaped))
        #expect(ownership.isNested("s:3Lib4DeepV", first) && ownership.isNested(second, "s:3Lib3LowV"))
        #expect(ownership.isNested("s:3Lib4DeepV", second) == false)
        #expect(ownership.isNested(first, "s:3Lib3LowV") == false)
        #expect(ownership.isNested(first, second) == false)
        #expect(ownership.isNested("s:3Lib5OtherV3FarV", "s:3Lib5OtherV"))
        #expect(ownership.isNested("s:3Lib5OtherV3FarV", first) == false)
    }

    @Test("""
        two Objective-C classes one `@objc(Twin)` gives one USR are one type, named as its first definition is, \
        and what is nested in either is nested in it
        """, arguments: classOrders)
    func renamedClasses(names: [String]) throws {
        let records = CollectorHarness.types(Self.classSource(names))
        let file = try #require(records.first?.file)
        let twin = Self.classUSR("Twin")
        let ownership = Self.ownership(Self.classDefinitions(names, usrs: [twin, twin]), in: file, records: records)

        #expect(ownership.types.count == 5)
        #expect(Self.escaped(ownership.types[twin]?.identity.typePath ?? "") == Self.escaped(names[0]))
        #expect(ownership.isNested("s:3Lib4DeepV", twin) && ownership.isNested("s:3Lib3LowV", twin))
    }

    @Test("""
        two Objective-C classes naming each other: each has its row, its referrer, its edge and its functions' \
        references, the two make a cycle, a function naming both refers to each, and no USR is in a disagreement
        """, arguments: SpelledTypeTests.orders)
    func classEdges(names: [String]) throws {
        let library = try SpelledClasses(first: names[0], second: names[1])
        defer { library.remove() }
        let coupling = library.coupling
        let usrs = names.map { Self.classUSR($0).text }

        #expect(coupling.types.count == 2)
        for (place, usr) in usrs.enumerated() {
            let row = try #require(coupling.types.first { $0.usr.utf8.elementsEqual(usr.utf8) })
            #expect(Self.escaped(row.typePath) == Self.escaped(names[place]))
            // The other class and `both(_:_:)`.
            #expect(row.referrersSameModule == 2 && row.cycle == 1)
        }
        let edges = coupling.typeEdges.rows.compactMap { row -> String? in
            guard case let .owner(usr, _) = row.from, row.mask.contains(.edge) else {
                return nil
            }
            return Self.escaped(usr + " " + row.toUsr)
        }
        #expect(edges.sorted() == [usrs[0] + " " + usrs[1], usrs[1] + " " + usrs[0]].map(Self.escaped).sorted())
        #expect(coupling.familyTypeReferences.filter { $0.family.contains("both") }.count == 2)

        let join = library.join
        #expect(join.disagreements.isEmpty && join.primary.count == library.scan.records.count)
        #expect(Set(join.primary.values).count == library.scan.records.count)
        let stored = coupling.typeEdges.rows.map { Self.escaped($0.toUsr) }
        #expect(Set(stored) == Set(usrs.map(Self.escaped)))
    }

    @Test("""
        each method of the two classes has its own callers, though the two methods' USRs are equal to a `String`
        """, arguments: SpelledTypeTests.orders)
    func classMethods(names: [String]) throws {
        let library = try SpelledClasses(first: names[0], second: names[1])
        defer { library.remove() }
        let facts = library.coupling.records
        let counts = library.scan.records.filter { $0.name == "same" }.map { record in
            facts[record.key]?.references.sameModule
        }

        #expect(counts == [1, 0])
    }

    @Test("""
        an unused Objective-C class covers its own functions, by USR and, for a function without one, by type \
        path; not those of the other class or of a type nested in it
        """, arguments: classOrders)
    func classDeadCode(names: [String]) throws {
        let source = """
            @objc class \(names[0]) { func one() {} }
            @objc class \(names[1]) { func two() {}
                struct Low { func three() {} } }
            struct \(Self.structName) { func four() {} }
            """
        let file = try #require(CollectorHarness.types(source).first?.file)
        let usrs = names.map { Self.classUSR($0).text }
        let low = "s:3Lib3LowV"
        let method = IndexSymbolKind.instanceMethod
        let definitions = [
            Self.definition(usrs[0], names[0], IndexSymbolKind.class, line: 1, column: 13),
            Self.definition(usrs[1], names[1], IndexSymbolKind.class, line: 2, column: 13),
            Self.definition(low, "Low", IndexSymbolKind.struct, line: 3, column: 12),
            Self.definition(low + "5threeyyF", "three()", method, line: 3, column: 23, parent: low)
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
        let rules = DeadCodeRules(scan: scan, index: DeadCodeIndex(join: join, records: records, ownership: ownership))
        let named = Dictionary(uniqueKeysWithValues: records.map { ($0.key, $0.name) })
        let covered = names.indices.map { place in
            let position = SourcePosition(line: place + 1, column: 13)
            let entry = SpelledTypes.unused(
                usrs[place],
                (kind: "class", name: names[place]),
                at: position,
                of: file,
                ordinal: place + 1
            )
            return Set(rules.cover(of: entry).keys.compactMap { named[$0] })
        }

        #expect(join.primary.count == 1)
        #expect(covered == [["one"], ["two", "three"]])
    }
}
