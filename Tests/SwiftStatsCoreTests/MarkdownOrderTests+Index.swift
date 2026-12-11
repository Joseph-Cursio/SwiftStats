//
//  MarkdownOrderTests+Index.swift
//  SwiftStatsCoreTests
//
//  The Build and index and Dead code sections' own orders, on the Index
//  fixture's scan, compare texts in NFC by their bytes (decided
//  2026-12-08): modules by name in the USR, type-check and dead-code
//  tables, the types other modules reference as much by module, type path
//  and file, compiler warnings as frequent by ID and group, and other
//  hints by name.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension MarkdownOrderTests {
    /// A file of the Index fixture.
    private static let indexFile = "Sources/IndexCore/A.swift"

    /// `index` with `types` in place of its own.
    private static func replacing(_ index: IndexReport, types: [IndexTypeRow]) -> IndexReport {
        IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: index.records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: index.moduleEdges,
            types: types,
            familyReferences: index.familyReferences,
            familyTypeReferences: index.familyTypeReferences,
            files: index.files,
            edgeLists: index.edgeLists
        )
    }

    /// A type of `module` at `typePath`, in `typeFile`, that one other
    /// module references.
    private static func type(_ module: String, _ typePath: String, in typeFile: String?) -> IndexTypeRow {
        IndexTypeRow(
            module: module,
            typePath: typePath,
            typeFile: typeFile,
            usr: "s:" + module + typePath + (typeFile ?? ""),
            referrersSameModule: 0,
            referrersOtherModules: 1,
            referrersTests: 0,
            cycle: nil
        )
    }

    /// A compiler warning `rule` in `category` on line 1 of a fixture file.
    private static func warning(_ rule: String, category: String?) -> Finding {
        Finding(
            tool: WarningReader.tool,
            rule: rule,
            category: category,
            kind: .defect,
            severity: "warning",
            message: "a warning",
            symbol: nil,
            locations: [FindingLocation(file: indexFile, line: 1, column: 1, attachedTo: .file, owner: nil)]
        )
    }

    /// An entry like `model` in the production run for each of `hints`.
    private static func hinted(_ hints: [String], like model: DeadCodeDeclaration) -> [DeadCodeDeclaration] {
        hints.enumerated().map { offset, hint in
            DeadCodeDeclaration(
                run: .production,
                ordinal: model.ordinal + hints.count + offset,
                hint: hint,
                hintText: nil,
                kind: model.kind,
                name: model.name,
                accessibility: model.accessibility,
                attributes: [],
                modifiers: [],
                ids: [],
                modules: model.modules,
                entryClass: .production,
                file: model.file,
                line: model.line,
                column: model.column,
                place: model.place,
                owner: model.owner,
                module: model.module,
                strippedLines: nil
            )
        }
    }

    /// The cells `cell` names in the fan-in table of `index` given a type
    /// `make` makes from each of `listed`, in that order.
    private static func fanIn(
        _ index: IndexReport,
        _ listed: [String],
        make: (String) -> IndexTypeRow,
        cell: (String) -> String
    ) -> [[UInt8]] {
        let lines = MarkdownIndex.coupling(replacing(index, types: listed.map(make)))
        return cells(lines, column: 0, among: listed.map(cell))
    }

    @Test("""
        the USR and type-check tables list modules by name, the types other modules reference as much by module, \
        type path and file, and warnings as frequent by ID and group, in NFC bytes
        """)
    func buildAndIndex() async throws {
        try await IndexHarness.scan(indexed: true) { snapshot in
            let scan = snapshot.report
            let model = try #require(scan.rollups.first { $0.scope == .module && $0.index != nil })
            let index = try #require(scan.index)
            let build = try #require(scan.build)
            for listing in M4OrderTests.listings {
                let ordered = [listing.first, listing.second]
                for listed in listing.listed {
                    let modules = MarkdownIndex.render(try Self.modules(scan, replacing: model, by: listed))
                    #expect(Self.cells(modules, column: 0, among: listed) == Self.repeated(listing, 2))

                    let byModule = { (name: String) in MarkdownCode.span(name + "::T") }
                    let modulesFirst = Self.fanIn(index, listed, make: { Self.type($0, "T", in: nil) }, cell: byModule)
                    #expect(modulesFirst == Self.bytes(ordered.map(byModule)))
                    let byPath = { (name: String) in MarkdownCode.span("M::" + name) }
                    let pathsNext = Self.fanIn(index, listed, make: { Self.type("M", $0, in: nil) }, cell: byPath)
                    #expect(pathsNext == Self.bytes(ordered.map(byPath)))
                    let byFile = { (name: String) in MarkdownCode.span("M::T") + " (\(name))" }
                    let filesLast = Self.fanIn(index, listed, make: { Self.type("M", "T", in: $0) }, cell: byFile)
                    #expect(filesLast == Self.bytes(ordered.map(byFile)))

                    var byRule = scan
                    byRule.findings = listed.map { Self.warning($0, category: nil) }
                    let rules = MarkdownIndex.warnings(byRule, build: build)
                    #expect(Self.cells(rules, column: 0, among: listed) == Self.repeated(listing, 1))
                    var byGroup = scan
                    byGroup.findings = listed.map { Self.warning("r", category: $0) }
                    let groups = MarkdownIndex.warnings(byGroup, build: build)
                    #expect(Self.cells(groups, column: 1, among: listed) == Self.repeated(listing, 1))
                }
            }
        }
    }

    @Test("the Dead code section lists modules and other hints by name in NFC bytes")
    func deadCode() async throws {
        try await IndexHarness.scan(indexed: true) { snapshot in
            let dead = try #require(snapshot.report.deadCode)
            let declaration = try #require(dead.declarations.last { $0.run == .production && $0.isUnusedProduction })
            let model = try #require(snapshot.report.rollups.first { $0.scope == .module && $0.deadCode != nil })
            for listing in M4OrderTests.listings {
                for listed in listing.listed {
                    let scan = try Self.modules(snapshot.report, replacing: model, by: listed)
                    let modules = MarkdownDeadCode.render(scan, runs: [])
                    #expect(Self.cells(modules, column: 0, among: listed) == Self.repeated(listing, 1))

                    let added = try IndexHarness.adding(Self.hinted(listed, like: declaration), to: snapshot)
                    let lines = MarkdownDeadCode.render(added.report, runs: [])
                    let expected = "Other hints: production run 1 \(listing.first), 1 \(listing.second)."
                    #expect(lines.contains { Array($0.utf8) == Array(expected.utf8) })
                }
            }
        }
    }
}
