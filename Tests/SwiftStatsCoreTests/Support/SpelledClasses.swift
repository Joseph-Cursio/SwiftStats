//
//  SpelledClasses.swift
//  SwiftStatsCoreTests
//
//  A library whose two files each declare an Objective-C class `Écho`, one
//  spelled in NFC, one in NFD: their USRs, and those of the method each
//  has, hold the name as written, so `String`'s `==` reads them as equal
//  (issue 71). Each class has a property of the other, the first calls its
//  own method, and a function names both. The files are measured as a scan
//  measures them; the index's occurrences are written by hand, as Swift
//  6.4.4 stores them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The library, with `É` spelled in either order.
struct SpelledClasses {
    /// A symbol of the library, as the index names it.
    private struct Symbol {
        /// Its USR.
        let usr: String
        /// Its name.
        let name: String
        /// Its kind, raw.
        let kind: Int
        /// Its subkind, raw.
        var subkind = IndexSymbolKind.Subkind.plain
    }

    /// The files, one for each class.
    static let files = ["Sources/Lib/A.swift", "Sources/Lib/B.swift"]
    /// The roles of a call and its relation to the caller.
    private static let call = (
        own: IndexSymbolKind.Role.reference | IndexSymbolKind.Role.call,
        related: IndexSymbolKind.RelationRole.calledBy | IndexSymbolKind.RelationRole.containedBy
    )

    /// The roles of an accessor's definition and its relation to the
    /// property.
    private static let accessor = (
        own: IndexSymbolKind.Role.definition,
        related: IndexSymbolKind.RelationRole.childOf | IndexSymbolKind.RelationRole.accessorOf
    )

    /// What the collectors have of the scan.
    let scan: IndexAdapter.Scan
    /// The records' USRs.
    let join: USRJoin
    /// The coupling the occurrences give.
    let coupling: IndexCoupling
    /// The package.
    private let package: TemporaryPackage

    /// The library, the first class named `first`, the second `second`.
    init(first: String, second: String) throws {
        let names = [first, second]
        let sources = names.indices.map { place in
            """
            @objc class \(names[place]) {
                var other: \(names[1 - place])?
                @objc func same() {}
                @objc var size: Int { get { 1 } }
            """
        }
        let texts = [
            sources[0] + "\n    func call() { same() }\n}\n",
            sources[1] + "\n}\nfunc both(_ one: \(first), _ two: \(second)) {}\n"
        ]
        package = try TemporaryPackage(Dictionary(uniqueKeysWithValues: zip(Self.files, texts)))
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
        let snapshot = IndexSnapshot(
            units: Self.files.map(SpelledTypes.unit),
            records: try names.indices.map { place in
                let lines = texts[place].components(separatedBy: "\n")
                return IndexSnapshot.Record(
                    name: Self.files[place],
                    path: Self.files[place],
                    occurrences: try Self.occurrences(names, in: place, lines: lines)
                )
            }
        )
        let paths = Set(Self.files)
        join = USRJoin(snapshot: snapshot, records: scan.records, files: paths, changedFiles: [])
        coupling = IndexCoupling(
            snapshot: snapshot,
            join: join,
            scan: scan,
            joinable: paths,
            packageTargets: ["Lib"]
        )
    }

    /// The occurrences of the file declaring the class `names[place]`,
    /// whose lines are `lines`.
    private static func occurrences(_ names: [String], in place: Int, lines: [String]) throws -> [IndexOccurrenceFact] {
        let classes = names.map { Symbol(usr: "c:@M@Lib@objc(cs)" + $0, name: $0, kind: IndexSymbolKind.class) }
        let mangled = ["s:3Lib007cho_miaC", "s:3Lib008Echo_vvcC"][place]
        let (own, other) = (classes[place], classes[1 - place])
        let property = Symbol(usr: mangled + "5otherACSgvp", name: "other", kind: IndexSymbolKind.instanceProperty)
        let method = Symbol(usr: own.usr + "(im)same", name: "same()", kind: IndexSymbolKind.instanceMethod)
        let size = Symbol(usr: own.usr + "(py)size", name: "size", kind: IndexSymbolKind.instanceProperty)
        let getter = Symbol(
            usr: own.usr + "(im)size",
            name: "getter:size",
            kind: IndexSymbolKind.instanceMethod,
            subkind: IndexSymbolKind.Subkind.accessorGetter
        )
        let shared = [
            defined(own, at: try position(after: "@objc class ", in: lines), in: nil),
            defined(property, at: try position(after: "    var ", in: lines), in: own),
            named(other, at: try position(after: "var other: ", in: lines), in: property),
            defined(method, at: try position(after: "@objc func ", in: lines), in: own),
            defined(size, at: try position(after: "@objc var ", in: lines), in: own),
            occurrence(of: getter, at: try position(after: "Int { ", in: lines), roles: accessor, related: size)
        ]
        guard place == 1 else {
            let caller = Symbol(usr: mangled + "4callyyF", name: "call()", kind: IndexSymbolKind.instanceMethod)
            let called = try position(after: "func call() { ", in: lines)
            return shared + [
                defined(caller, at: try position(after: "    func ", in: lines), in: own),
                occurrence(of: method, at: called, roles: call, related: caller)
            ]
        }
        let both = Symbol(
            usr: "s:3Lib4bothyyAA007cho_miaC_AA008Echo_vvcCtF",
            name: "both(_:_:)",
            kind: IndexSymbolKind.function
        )
        return shared + [
            defined(both, at: try position(after: "func ", in: lines, last: true), in: nil),
            named(classes[0], at: try position(after: "_ one: ", in: lines), in: both),
            named(classes[1], at: try position(after: "_ two: ", in: lines), in: both)
        ]
    }

    /// The place after `text` on the first of `lines` holding it, or the
    /// last, by bytes.
    private static func position(
        after text: String,
        in lines: [String],
        last: Bool = false
    ) throws -> SourcePosition {
        let holds = { (line: String) in line.contains(text) }
        let line = try #require(last ? lines.lastIndex(where: holds) : lines.firstIndex(where: holds), "no \(text)")
        let range = try #require(lines[line].range(of: text))
        return SourcePosition(line: line + 1, column: lines[line][..<range.upperBound].utf8.count + 1)
    }

    /// The definition of `symbol`, a child of `parent` when given.
    private static func defined(
        _ symbol: Symbol,
        at position: SourcePosition,
        in parent: Symbol?
    ) -> IndexOccurrenceFact {
        let roles = (own: IndexSymbolKind.Role.definition, related: IndexSymbolKind.RelationRole.childOf)
        return occurrence(of: symbol, at: position, roles: roles, related: parent)
    }

    /// A reference to `symbol` that `container` contains.
    private static func named(
        _ symbol: Symbol,
        at position: SourcePosition,
        in container: Symbol
    ) -> IndexOccurrenceFact {
        let roles = (own: IndexSymbolKind.Role.reference, related: IndexSymbolKind.RelationRole.containedBy)
        return occurrence(of: symbol, at: position, roles: roles, related: container)
    }

    /// The occurrence of `symbol` with `roles`, related to `related` when
    /// given.
    private static func occurrence(
        of symbol: Symbol,
        at position: SourcePosition,
        roles: (own: UInt64, related: UInt64),
        related: Symbol?
    ) -> IndexOccurrenceFact {
        let relations = related.map { other in
            [
                IndexOccurrenceFact.Relation(
                    roles: roles.related,
                    usr: SpelledName(other.usr),
                    name: other.name,
                    kind: other.kind,
                    subkind: other.subkind,
                    properties: 0
                )
            ]
        }
        return IndexOccurrenceFact(
            line: position.line,
            column: position.column,
            roles: relations == nil ? roles.own : roles.own | roles.related,
            usr: SpelledName(symbol.usr),
            name: symbol.name,
            kind: symbol.kind,
            subkind: symbol.subkind,
            properties: 0,
            relations: relations ?? []
        )
    }

    /// Removes the package.
    func remove() {
        package.remove()
    }
}
