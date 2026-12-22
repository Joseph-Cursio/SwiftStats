//
//  SpelledTypes.swift
//  SwiftStatsCoreTests
//
//  A library whose two files each declare a struct `Écho`, one spelled with
//  one scalar for `É` (NFC), one with an `E` and a combining accent (NFD):
//  two types to Swift, whose names `String`'s `==` reads as equal. The
//  first names the second's nested `Deep`, `Deep` names the first, and a
//  function names both. The files are measured as a scan measures them;
//  the index's occurrences are written by hand, as Swift 6.4.4 stores them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The library, with `É` spelled in either order.
struct SpelledTypes {
    /// The bits of an occurrence and its relation.
    private typealias Roles = (own: UInt64, related: UInt64)

    /// A symbol of the library, as the index names it.
    private struct Symbol {
        /// Its USR.
        let usr: String
        /// Its name.
        let name: String
        /// Its kind, raw.
        let kind: Int
    }

    /// A line of a file: the first holding `text`.
    private struct Line {
        /// The file.
        let file: String
        /// What it holds.
        let text: String
    }

    /// A definition's, a child of its parent.
    private static let definition: Roles = (IndexSymbolKind.Role.definition, IndexSymbolKind.RelationRole.childOf)
    /// A reference's, contained by a declaration.
    private static let reference: Roles = (IndexSymbolKind.Role.reference, IndexSymbolKind.RelationRole.containedBy)
    /// The file declaring the first struct.
    static let firstFile = "Sources/Lib/A.swift"
    /// The file declaring the second struct, `Deep` and `both(_:_:)`.
    static let secondFile = "Sources/Lib/B.swift"
    /// The first struct's USR.
    static let first = "s:3Lib007cho_miaV"
    /// The second struct's USR.
    static let second = "s:3Lib008Echo_vvcV"
    /// The second struct's nested type's USR.
    static let deep = "s:3Lib008Echo_vvcV4DeepV"

    /// The first struct's name.
    let firstName: String
    /// The second struct's name.
    let secondName: String
    /// Each file's lines.
    let lines: [String: [String]]
    /// What the collectors have of the scan.
    let scan: IndexAdapter.Scan
    /// The package.
    private let package: TemporaryPackage

    /// The files' occurrences.
    private var occurrences: [String: [IndexOccurrenceFact]] {
        get throws {
            let structKind = IndexSymbolKind.struct
            let property = IndexSymbolKind.instanceProperty
            let one = Symbol(usr: Self.first, name: firstName, kind: structKind)
            let other = Symbol(usr: Self.second, name: secondName, kind: structKind)
            let inner = Symbol(usr: Self.deep, name: "Deep", kind: structKind)
            let down = Symbol(usr: "s:3Lib007cho_miaV4downSayAA008Echo_vvcV4DeepVGvp", name: "down", kind: property)
            let climb = Symbol(usr: Self.deep + "2upSayAA007cho_miaVGvp", name: "up", kind: property)
            let both = Symbol(
                usr: "s:3Lib4bothyyAA007cho_miaV_AA008Echo_vvcVtF",
                name: "both",
                kind: IndexSymbolKind.function
            )
            let place = { Line(file: $0, text: $1) }
            let downLine = place(Self.firstFile, "var down")
            let climbLine = place(Self.secondFile, "var up")
            let bothLine = place(Self.secondFile, "func both")
            return [
                Self.firstFile: [
                    try occurrence(of: one, on: place(Self.firstFile, "struct"), Self.definition, nil),
                    try occurrence(of: down, on: downLine, Self.definition, one),
                    try occurrence(of: other, on: downLine, Self.reference, down),
                    try occurrence(of: inner, on: downLine, Self.reference, down)
                ],
                Self.secondFile: [
                    try occurrence(of: other, on: place(Self.secondFile, "struct"), Self.definition, nil),
                    try occurrence(of: inner, on: place(Self.secondFile, "struct Deep"), Self.definition, other),
                    try occurrence(of: climb, on: climbLine, Self.definition, inner),
                    try occurrence(of: one, on: climbLine, Self.reference, climb),
                    try occurrence(of: both, on: bothLine, Self.definition, nil),
                    try occurrence(of: one, on: bothLine, Self.reference, both),
                    try occurrence(of: other, on: bothLine, Self.reference, both)
                ]
            ]
        }
    }

    /// The coupling the occurrences give.
    var coupling: IndexCoupling {
        get throws {
            let filed = try occurrences.sorted { $0.key < $1.key }
            let snapshot = IndexSnapshot(
                units: filed.map(\.key).map(Self.unit),
                records: filed.map { IndexSnapshot.Record(name: $0.key, path: $0.key, occurrences: $0.value) }
            )
            let files = Set(filed.map(\.key))
            return IndexCoupling(
                snapshot: snapshot,
                join: USRJoin(snapshot: snapshot, records: scan.records, files: files, changedFiles: []),
                scan: scan,
                joinable: files,
                packageTargets: ["Lib"]
            )
        }
    }

    /// The library, the first struct named `first`, the second `second`.
    init(first: String, second: String) throws {
        firstName = first
        secondName = second
        let sources = [
            Self.firstFile: [
                "struct \(first) {",
                "    var down: [\(second).Deep]",
                "    func one() -> Int { 1 }",
                "}"
            ],
            Self.secondFile: [
                "struct \(second) {",
                "    struct Deep {",
                "        var up: [\(first)]",
                "        func three() -> Int { 3 }",
                "    }",
                "    func two() -> Int { 2 }",
                "}",
                "extension \(second) { func four() -> Int { 4 } }",
                "func both(_ one: \(first), _ two: \(second)) {}"
            ]
        ]
        lines = sources
        package = try TemporaryPackage(sources.mapValues { $0.joined(separator: "\n") + "\n" })
        let measured = try TimingFigureTests.Library(package).measured
        scan = IndexAdapter.Scan(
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
    }

    /// The unit of `file`, of `Lib`, whose record has the file's name.
    static func unit(_ file: String) -> IndexSnapshot.Unit {
        IndexSnapshot.Unit(
            name: file,
            unitClass: .kept,
            module: "Lib",
            isPackageModule: true,
            path: file,
            triple: "arm64-apple-macos14.0",
            records: [file],
            moduleDependencies: []
        )
    }

    /// The unused type `usr`, named `name` at `position` of `file`, as
    /// outskirts lists it, with its kind there.
    static func unused(
        _ usr: String,
        _ entry: (kind: String, name: String),
        at position: SourcePosition,
        of file: String,
        ordinal: Int
    ) -> PeripheryEntry {
        PeripheryEntry(
            run: .production,
            ordinal: ordinal,
            hint: DeadCodeMapper.unusedHint,
            hintText: nil,
            kind: entry.kind,
            name: entry.name,
            accessibility: "internal",
            attributes: [],
            modifiers: [],
            ids: [usr],
            modules: ["Lib"],
            path: file,
            file: file,
            line: position.line,
            column: position.column,
            entryClass: .production
        )
    }

    /// Where `name` is on `line`, by its bytes.
    private func position(of name: String, on line: Line) throws -> SourcePosition {
        let texts = try #require(lines[line.file])
        let number = try #require(texts.firstIndex { $0.contains(line.text) }, "no line holds \(line.text)")
        let bytes = Array(texts[number].utf8)
        let offset = try #require(
            bytes.indices.first { bytes[$0...].starts(with: name.utf8) },
            "no \(name) in \(texts[number])"
        )
        return SourcePosition(line: number + 1, column: offset + 1)
    }

    /// The occurrence of `symbol` on `line` with `roles`, related to
    /// `related` when given.
    private func occurrence(
        of symbol: Symbol,
        on line: Line,
        _ roles: Roles,
        _ related: Symbol?
    ) throws -> IndexOccurrenceFact {
        let position = try position(of: symbol.name, on: line)
        return IndexOccurrenceFact(
            line: position.line,
            column: position.column,
            roles: related == nil ? roles.own : roles.own | roles.related,
            usr: SpelledName(symbol.usr),
            name: symbol.name,
            kind: symbol.kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: related.map { other in
                [
                    IndexOccurrenceFact.Relation(
                        roles: roles.related,
                        usr: SpelledName(other.usr),
                        name: other.name,
                        kind: other.kind,
                        subkind: IndexSymbolKind.Subkind.plain,
                        properties: 0
                    )
                ]
            } ?? []
        )
    }

    /// The unused struct `usr` as outskirts lists it, the `ordinal`th.
    func unused(_ usr: String, ordinal: Int) throws -> PeripheryEntry {
        let isFirst = usr == Self.first
        let name = isFirst ? firstName : secondName
        let file = isFirst ? Self.firstFile : Self.secondFile
        let position = try position(of: name, on: Line(file: file, text: "struct"))
        return Self.unused(usr, (kind: "struct", name: name), at: position, of: file, ordinal: ordinal)
    }

    /// Removes the package.
    func remove() {
        package.remove()
    }
}
