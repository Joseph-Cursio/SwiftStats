//
//  BuilderJoinModel.swift
//  SwiftStatsCoreTests
//
//  What `SyntaxCouplingBuilder` stores for a fixed two-file base and one
//  draw of edits: the types, the edges with every field, the numbered
//  cycles and the warnings in order (M7b design, §2.4, §3.2, §3.3, §3.6,
//  §3.7 and erratum E15). Written from those sections' words, the readings
//  settled for the places where they are open, and the type signatures; its
//  author had not read the files under `Sources/SwiftStatsCore/Coupling`,
//  their tests, or the other models of the syntax side. It shares two
//  things with the test: `ReachabilityModel` for the drawn cycles, and the
//  base, whose notes say by hand which record is whose. It never asks the
//  product's join.
//
//  This file holds the model's input and output and the join of the types.
//  `+Edges` has the edges, their references and the cycles, and `+Warnings`
//  the warnings.
//
//  Read where the words leave something open:
//  - An edge drawn twice whose endpoint isn't stored counts twice in the
//    dropped-edge warning, which counts edges as SwiftCodeMetrics lists
//    them. A second entry of a stored edge is passed over with no warning.
//  - A member left out of a cycle adds nothing to that warning's number
//    beyond its own edges.
//  - Edges come in the identity order of their source, then their target:
//    the words key them by those ordinals and name no other order.
//  - Cycles are numbered from 1.
//  - A cycle is a component of the drawn edges as they are. The nesting
//    family isn't taken out: that is SwiftCodeMetrics' part, and the draw
//    says what it reports.
//  - `kinds` holding `typealias` changes nothing in `aliasOnly`; the words
//    leave that to a rule of the cross-check.
//  - Only a joined type has an identity, so half of a split type whose
//    record is left out never clashes with the other half.
//  - A nominal type's place is its primary record's. The words give a place
//    for a group alone (its first extension's, whether or not SwiftStats
//    has the record) and for the disagreement warning.
//
//  A second reader corrected one reading, from the words of §3.7's table:
//  an extension's name in its warning had the target, as a type's has
//  (`Lib.Aa`), and is now the name alone (`Aa`). The table writes
//  `extension of <name> at <file>:<line>` for an extension, and
//  `<module>.<path>` for a type. It doesn't say whether the name is as
//  spelled or as resolved; the base's extensions are the same either way.
//
//  The base's names are ASCII, so `CodePointOrder` and `NFC.precedes` are
//  one order here, written out as `precedes(_:_:)`.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

/// The builder's report on the fixed base after a draw, from the design's
/// words.
struct BuilderJoinModel {
    /// One of SwiftStats' type records in the base, which has one for each
    /// declaration. An extension's is also SwiftCodeMetrics' extension fact:
    /// the two have one file and one range.
    struct Record: Sendable, Hashable {
        /// The path of the type it declares or extends, `Bb.Inner`.
        let type: String
        /// Whether it is an extension.
        let isExtension: Bool
        /// The file it is in.
        let file: String
        /// Its bytes in the file's tree.
        let range: Range<Int>
        /// The line it starts on.
        let line: Int
    }

    /// A place in the base where a reference may stand.
    struct Slot: Sendable, Hashable {
        /// What the draw's labels call it.
        let name: String
        /// The file it is in.
        let file: String
        /// Its byte offset in the file's tree.
        let offset: Int
        /// Its line.
        let line: Int
        /// Whether it is in an `#if`.
        let isConditional: Bool
        /// The records around it, as places in the base's list, from the
        /// innermost out.
        let enclosing: [Int]
    }

    /// A file of the base.
    struct SourceFile: Sendable, Hashable {
        /// Its path.
        let name: String
        /// The tree offset each line starts at, from line 1.
        let lineStarts: [Int]
        /// The bytes of each `#if` block, up to the end of its `#endif`.
        let conditionals: [Range<Int>]
    }

    /// The fixed package.
    struct Base: Sendable, Hashable {
        /// The target, which is also the module's name.
        let module: String
        /// Its files.
        let files: [SourceFile]
        /// SwiftStats' records, in the order the files are read.
        let records: [Record]
        /// The places a reference may stand.
        let slots: [Slot]
        /// The type declared once in each of two files, which a draw may
        /// split.
        let splitPath: String
    }

    /// A type of SwiftCodeMetrics' module, as its `TypeKey` names it.
    struct ModuleType: Sendable, Hashable {
        /// Its path, joined with dots.
        let path: String
        /// Its file, when it is keyed by one.
        let file: String?
    }

    /// An edge SwiftCodeMetrics lists.
    struct DrawnEdge: Sendable, Hashable {
        /// The type it goes from.
        let source: ModuleType
        /// The type it goes to.
        let target: ModuleType
        /// Its kinds, in any order.
        let kinds: [EdgeKind]
        /// What the target is, when it says.
        let targetClass: TargetClass?
        /// Whether every mention is weak or unowned.
        let isWeakOrUnowned: Bool
    }

    /// A type reference SwiftCodeMetrics lists.
    struct Reference: Sendable, Hashable {
        /// The type whose declarations hold it, or nil for a function's.
        let holder: ModuleType?
        /// Where it stands, as a place in the base's slots.
        let slot: Int
        /// The type it names, when that resolved.
        let target: ModuleType?
        /// Where the type it names is declared.
        let bucket: TypeBucket?
        /// How it is written.
        let spelling: String
    }

    /// One draw of edits of the base.
    struct Draw: Sendable, Hashable {
        /// The records left out of SwiftStats' list, as places in the
        /// base's.
        let omitted: Set<Int>
        /// The files the split type is keyed by, in SwiftCodeMetrics' order
        /// of the two types; empty when it is one type, keyed by none.
        let splitFiles: [String]
        /// The edges, in SwiftCodeMetrics' order.
        let edges: [DrawnEdge]
        /// The references.
        let references: [Reference]
    }

    /// A stored type.
    struct StoredType: Equatable {
        /// Its identity.
        let identity: SyntaxTypeIdentity
        /// The file of its primary record, or of its first extension for a
        /// group.
        let file: String
        /// That declaration's line.
        let line: Int
        /// The number of the cycle it is in, if any.
        let cycle: Int?
    }

    /// A stored edge.
    struct StoredEdge: Equatable {
        /// The type it goes from.
        let source: SyntaxTypeIdentity
        /// The type it goes to.
        let target: SyntaxTypeIdentity
        /// Its kinds' raw values, sorted, each once.
        let kinds: [String]
        /// What the target is, as its raw value.
        let targetClass: String?
        /// Whether every mention is weak or unowned.
        let weakOrUnowned: Bool
        /// The references credited to it.
        let references: Int
        /// Whether there are some and each spells through a typealias.
        let aliasOnly: Bool
        /// The credited references in an `#if`.
        let conditionalReferences: Int
        /// The file of the first credited reference that has a position.
        let file: String?
        /// That reference's line.
        let line: Int?
    }

    /// A numbered cycle.
    struct StoredCycle: Equatable {
        /// Its number.
        let number: Int
        /// Its members, in identity order.
        let members: [SyntaxTypeIdentity]
    }

    /// The fixed package.
    let base: Base
    /// The edits.
    let draw: Draw

    /// The records SwiftStats has.
    var presentRecords: [Record] {
        base.records.indices.filter { draw.omitted.contains($0) == false }.map { base.records[$0] }
    }

    /// SwiftCodeMetrics' types, in its order: one for each path, but for
    /// the split type's two.
    var moduleTypes: [ModuleType] {
        var paths: [String] = []
        for record in base.records where paths.contains(record.type) == false {
            paths.append(record.type)
        }
        return paths.flatMap { path in
            path == base.splitPath && draw.splitFiles.isEmpty == false
                ? draw.splitFiles.map { ModuleType(path: path, file: $0) }
                : [ModuleType(path: path, file: nil)]
        }
    }

    /// The types that some record joins, in SwiftCodeMetrics' order.
    var joinedTypes: [ModuleType] {
        moduleTypes.filter { type in
            isGroup(type)
                ? presentRecords.contains { $0.isExtension && $0.type == type.path }
                : joinedRecords(of: type).isEmpty == false
        }
    }

    /// The types stored: the joined ones, without the second of two on one
    /// identity (§3.6).
    var storedTypes: [ModuleType] {
        var taken: [SyntaxTypeIdentity] = []
        return joinedTypes.filter { type in
            let identity = identity(of: type)
            guard taken.contains(identity) == false else {
                return false
            }
            taken.append(identity)
            return true
        }
    }

    /// The report's types, in identity order.
    var types: [StoredType] {
        let cycles = cycles
        return storedTypes
            .compactMap { type -> StoredType? in
                guard let place = isGroup(type) ? extensions(of: type).first : primaryRecord(of: type) else {
                    return nil
                }
                let identity = identity(of: type)
                return StoredType(
                    identity: identity,
                    file: place.file,
                    line: place.line,
                    cycle: cycles.first { $0.members.contains(identity) }?.number
                )
            }
            .sorted { Self.precedes(Self.key($0.identity), Self.key($1.identity)) }
    }

    /// Whether `lhs` comes before `rhs`, text by text, by their scalars.
    static func precedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs) { left, right in
            left.unicodeScalars.lexicographicallyPrecedes(right.unicodeScalars)
        }
    }

    /// The texts an identity is ordered by.
    static func key(_ identity: SyntaxTypeIdentity) -> [String] {
        [
            identity.module,
            identity.typePath,
            identity.typeFile,
            identity.kindClass == .group ? "extensionGroup" : "nominal",
            identity.localTo
        ]
    }

    /// Whether `type` is declared outside the module, so that only its
    /// extensions are here.
    func isGroup(_ type: ModuleType) -> Bool {
        base.records.contains { $0.type == type.path && $0.isExtension == false } == false
    }

    /// The records that join the nominal `type`: its declarations', in its
    /// own file alone when it is keyed by one. An extension's joins by
    /// position and isn't among them.
    func joinedRecords(of type: ModuleType) -> [Record] {
        presentRecords.filter { record in
            record.isExtension == false && record.type == type.path && (type.file ?? record.file) == record.file
        }
    }

    /// SwiftCodeMetrics' extension facts of `type`, which it has whether or
    /// not SwiftStats has their records.
    func extensions(of type: ModuleType) -> [Record] {
        base.records.filter { $0.isExtension && $0.type == type.path }
    }

    /// The first record that joins the nominal `type`, by file and place.
    func primaryRecord(of type: ModuleType) -> Record? {
        joinedRecords(of: type).min { lhs, rhs in
            lhs.file == rhs.file
                ? lhs.range.lowerBound < rhs.range.lowerBound
                : Self.precedes([lhs.file], [rhs.file])
        }
    }

    /// The identity of a joined type. SwiftStats takes no type of the base
    /// for file-scoped, and its reading is kept.
    func identity(of type: ModuleType) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: base.module,
            typePath: type.path,
            typeFile: "",
            kindClass: isGroup(type) ? .group : .nominal,
            localTo: ""
        )
    }
}
