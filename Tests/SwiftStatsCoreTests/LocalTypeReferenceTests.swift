//
//  LocalTypeReferenceTests.swift
//  SwiftStatsCoreTests
//
//  A function's references to a type of its own body (M7, design §4.4): a
//  local type's identity names no function, so a row for one would read as
//  a reference to the top-level type of its name, and hidden coupling would
//  take the two for dependent. The file is measured as a scan measures it;
//  the index's occurrences are written by hand, as Swift 6.4 stores them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A local type and a top-level type of one name.
@Suite("Family references and local types")
struct LocalTypeReferenceTests {
    /// A symbol, as the index names it.
    private struct Symbol {
        /// Its USR.
        let usr: String
        /// Its name.
        let name: String
        /// Its kind, raw.
        let kind: Int
    }

    /// The file.
    private static let file = "Sources/Lib/A.swift"
    /// `Finder` at the top level, a function with a `Finder` of its own, one
    /// that names the first, and one with a type nested in a local one.
    private static let source = """
        struct Finder { func find() -> Int { 8 } }
        func caller() -> Int { struct Finder {}; _ = Finder(); return 1 }
        func user() -> Int { Finder().find() }
        func holder() -> Int { struct Outer { struct Inner {} }; _ = Outer.Inner(); return 1 }

        """
    /// The top-level `Finder`'s USR.
    private static let finder = "s:3Lib6FinderV"
    /// `caller()`'s USR.
    private static let caller = "s:3Lib6callerSiyF"
    /// `caller()`'s `Finder`'s USR.
    private static let localFinder = "s:3Lib6callerSiyF6FinderL_V"
    /// `user()`'s USR.
    private static let user = "s:3Lib4userSiyF"
    /// `holder()`'s USR.
    private static let holder = "s:3Lib6holderSiyF"
    /// `holder()`'s `Outer`'s USR.
    private static let localOuter = "s:3Lib6holderSiyF5OuterL_V"
    /// `Outer.Inner`'s USR.
    private static let localInner = "s:3Lib6holderSiyF5OuterL_V5InnerV"

    /// The occurrences in the file.
    private static let occurrences = [
        definition(finder, "Finder", IndexSymbolKind.struct, at: (1, 8), in: nil),
        definition(caller, "caller()", IndexSymbolKind.function, at: (2, 6), in: nil),
        definition(localFinder, "Finder", IndexSymbolKind.struct, at: (2, 31), in: caller),
        reference(localFinder, "Finder", at: (2, 46), in: caller),
        definition(user, "user()", IndexSymbolKind.function, at: (3, 6), in: nil),
        reference(finder, "Finder", at: (3, 22), in: user),
        definition(holder, "holder()", IndexSymbolKind.function, at: (4, 6), in: nil),
        definition(localOuter, "Outer", IndexSymbolKind.struct, at: (4, 31), in: holder),
        definition(localInner, "Inner", IndexSymbolKind.struct, at: (4, 46), in: localOuter),
        reference(localOuter, "Outer", at: (4, 62), in: holder),
        reference(localInner, "Inner", at: (4, 68), in: holder)
    ]

    /// The definition of `usr` at a line and column, a child of `parent`.
    private static func definition(
        _ usr: String,
        _ name: String,
        _ kind: Int,
        at place: (line: Int, column: Int),
        in parent: String?
    ) -> IndexOccurrenceFact {
        let relation = parent.map { (IndexSymbolKind.RelationRole.childOf, $0) }
        let symbol = Symbol(usr: usr, name: name, kind: kind)
        return occurrence(of: symbol, IndexSymbolKind.Role.definition, at: place, relation)
    }

    /// A reference to the struct `usr` in the function `container`.
    private static func reference(
        _ usr: String,
        _ name: String,
        at place: (line: Int, column: Int),
        in container: String
    ) -> IndexOccurrenceFact {
        occurrence(
            of: Symbol(usr: usr, name: name, kind: IndexSymbolKind.struct),
            IndexSymbolKind.Role.reference,
            at: place,
            (IndexSymbolKind.RelationRole.containedBy, container)
        )
    }

    /// An occurrence of `symbol` with `role`, related to another symbol.
    private static func occurrence(
        of symbol: Symbol,
        _ role: UInt64,
        at place: (line: Int, column: Int),
        _ relation: (role: UInt64, usr: String)?
    ) -> IndexOccurrenceFact {
        let relations = [relation].compactMap(\.self).map { related in
            IndexOccurrenceFact.Relation(
                roles: related.role,
                usr: SpelledName(related.usr),
                name: related.usr,
                kind: IndexSymbolKind.function,
                subkind: IndexSymbolKind.Subkind.plain,
                properties: 0
            )
        }
        return IndexOccurrenceFact(
            line: place.line,
            column: place.column,
            roles: role | (relation?.role ?? 0),
            usr: SpelledName(symbol.usr),
            name: symbol.name,
            kind: symbol.kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: relations
        )
    }

    /// The coupling the occurrences give on the measured file.
    private static func coupling() throws -> IndexCoupling {
        let package = try TemporaryPackage([file: source])
        defer { package.remove() }
        let measured = try TimingFigureTests.Library(package).measured
        let scan = IndexAdapter.Scan(
            root: package.root,
            records: measured.records,
            types: measured.types,
            files: measured.files,
            targets: TargetResolver.resolve(try package.describer.describePackage(at: package.root)),
            topLevelLines: measured.topLevelLines,
            fileScopedTypes: measured.fileScopedTypes,
            warnings: measured.warnings,
            parsed: PackageScanner.parsedByPath(measured.parsed)
        )
        let snapshot = IndexSnapshot(
            units: [SpelledTypes.unit(file)],
            records: [IndexSnapshot.Record(name: file, path: file, occurrences: occurrences)]
        )
        return IndexCoupling(
            snapshot: snapshot,
            join: USRJoin(snapshot: snapshot, records: scan.records, files: [file], changedFiles: []),
            scan: scan,
            joinable: [file],
            packageTargets: ["Lib"]
        )
    }

    @Test("a function has a reference to the top-level type it names, and none to a local type or one nested in it")
    func familyTypeReferences() throws {
        let coupling = try Self.coupling()

        #expect(coupling.familyTypeReferences == [
            IndexFamilyTypeReference(
                family: "Lib::func user() -> Int",
                module: "Lib",
                typePath: "Finder",
                typeFile: nil
            )
        ])
    }

    @Test("the local types keep their rows and what refers to them, which go by USR")
    func localTypeRows() throws {
        let coupling = try Self.coupling()
        let types = Dictionary(uniqueKeysWithValues: coupling.types.map { ($0.usr, $0) })

        #expect(Set(types.keys) == [Self.finder, Self.localFinder, Self.localOuter, Self.localInner])
        #expect(types[Self.finder]?.referrersSameModule == 1)
        #expect(types[Self.localFinder]?.typePath == "Finder")
        #expect(types[Self.localFinder]?.referrersSameModule == 1)
        let edges = Set(coupling.typeEdges.rows.map(\.toUsr))
        #expect(edges == [Self.finder, Self.localFinder, Self.localOuter, Self.localInner])
    }
}
