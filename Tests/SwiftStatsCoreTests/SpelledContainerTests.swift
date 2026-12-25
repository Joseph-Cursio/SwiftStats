//
//  SpelledContainerTests.swift
//  SwiftStatsCoreTests
//
//  Two files that each extend a type of another package, both types named
//  `Écho`, one with its accent in one scalar and one in two, and both
//  naming the package's own `Alpha`. Each side of the coupling has one
//  referrer for the two, spelled the same whichever file has which: as the
//  first spelling in code point order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Extensions whose types' names `String`'s `==` reads as equal.
@Suite("Extensions of types whose names differ only in Unicode form")
struct SpelledContainerTests {
    /// The files, in the order they are read.
    private static let files = ["Sources/Lib/A.swift", "Sources/Lib/B.swift"]

    /// The text of a file extending `name`.
    private static func text(_ name: String) -> String {
        "import Far\nextension \(name) where T == Alpha {}\n"
    }

    /// The reference to `Alpha` in the head of the extension of `name`.
    private static func reference(_ name: String) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: 2,
            column: "extension \(name) where T == ".utf8.count + 1,
            roles: IndexSymbolKind.Role.reference,
            usr: "s:3Lib5AlphaV",
            name: "Alpha",
            kind: IndexSymbolKind.struct,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: []
        )
    }

    /// The type edges the index gives when the files extend `names`.
    private static func indexEdges(_ names: [String]) throws -> [TypeEdges.Row] {
        let alpha = "Sources/Lib/Alpha.swift"
        let texts = Dictionary(uniqueKeysWithValues: zip(files, names.map(text)))
            .merging([alpha: "struct Alpha {}\n"]) { first, _ in first }
        let package = try TemporaryPackage(texts)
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
        let declared = TypeNestingTests.definition(
            "s:3Lib5AlphaV",
            "Alpha",
            IndexSymbolKind.struct,
            at: SourcePosition(line: 1, column: 8)
        )
        let occurrences = [(alpha, [declared])] + zip(files, names.map { [reference($0)] })
        let snapshot = IndexSnapshot(
            units: occurrences.map(\.0).map(SpelledTypes.unit),
            records: occurrences.map { IndexSnapshot.Record(name: $0.0, path: $0.0, occurrences: $0.1) }
        )
        let read = Set(occurrences.map(\.0))
        return IndexCoupling(
            snapshot: snapshot,
            join: USRJoin(snapshot: snapshot, records: scan.records, files: read, changedFiles: []),
            scan: scan,
            joinable: read,
            packageTargets: ["Lib"]
        ).typeEdges.rows
    }

    @Test(
        "the index's one row for the two is spelled the same whichever file is read first",
        arguments: SpelledTypeTests.orders
    )
    func indexRow(names: [String]) throws {
        let rows = try Self.indexEdges(names)
        let containers = rows.compactMap { row in
            if case .container(let description) = row.from { description } else { nil }
        }

        let expected = SpelledTypeTests.escaped("type:Lib|\(SpelledFacts.decomposed)|")
        #expect(containers.map(SpelledTypeTests.escaped) == [expected])
        #expect(rows.map(\.file) == [Self.files[0]])
    }

    @Test(
        "the source's one extension group for the two is spelled the same whichever file is read first",
        arguments: SpelledTypeTests.orders
    )
    func syntaxGroup(names: [String]) throws {
        let sources = [(name: "Alpha.swift", source: "struct Alpha {}\n")]
            + zip(["A.swift", "B.swift"], names).map { (name: $0, source: Self.text($1)) }
        let report = try SyntaxCouplingHarness.files(sources).built().report
        let groups = report.types.filter { $0.kindClass == .group }.map(\.typePath)

        #expect(groups.map(SpelledTypeTests.escaped) == [SpelledTypeTests.escaped(SpelledFacts.decomposed)])
        #expect(report.typeEdges.map { SpelledTypeTests.escaped($0.source.typePath) }
            == [SpelledTypeTests.escaped(SpelledFacts.decomposed)])
    }
}
