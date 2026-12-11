//
//  SyntaxTypeIdentities.swift
//  SwiftStatsCore
//
//  Each joined SwiftCodeMetrics type's identity (M7b, design §3.6): its
//  target, its path, its file when file-scoped, its kind class and its
//  `localTo`. A nominal type's file scope is SwiftStats' reading of its
//  primary record (`TypeIdentity`), so it equals M7's `typeIndex` key for
//  a type not nested in an extension; when SwiftCodeMetrics' file key
//  disagrees, the scan warns and keeps SwiftStats' reading. An extension
//  group is stored when one of its facts joined a record. Should two types
//  still map to one identity, the second in SwiftCodeMetrics' order isn't
//  stored. Each type record is given the identity of the type it joined,
//  an extension record that of the type holding its fact, which is what
//  the reference attribution credits.
//

import SwiftCodeMetrics

/// The identities of the stored syntax types.
struct SyntaxTypeIdentities {
    /// A stored type: its entry in the join and its identity.
    struct Stored: Hashable, Sendable {
        /// Its place in `SyntaxTypeJoin.Joined.entries`.
        let entry: Int
        /// Its identity.
        let identity: SyntaxTypeIdentity
    }

    /// The stored types, in SwiftCodeMetrics' order.
    private(set) var stored: [Stored] = []
    /// Each stored type's identity by its SwiftCodeMetrics key, by module
    /// place.
    private(set) var byKey: [[TypeKey: SyntaxTypeIdentity]]
    /// The identity each type record credits, by the record's place.
    private(set) var byRecord: [Int: SyntaxTypeIdentity] = [:]
    /// The warnings of file-scope disagreements and shared identities.
    private(set) var problems: [FunctionCouplingMapper.Problem] = []

    /// The identities of the types `context` joined, file scope read from
    /// `fileScopedTypes` (dotted paths by file).
    init(_ context: SyntaxCouplingBuilder.Context, fileScopedTypes: [String: Set<String>]) {
        let (syntax, joined) = (context.syntax, context.joined)
        byKey = syntax.modules.map { _ in [:] }
        var seen: [SyntaxTypeIdentity: TypeKey] = [:]
        var identityOfEntry: [Int: SyntaxTypeIdentity] = [:]
        for (index, entry) in joined.entries.enumerated() {
            let key = syntax.modules[entry.module].analysis.types[entry.result].key
            guard let identity = identity(of: entry, key: key, in: context, fileScopedTypes: fileScopedTypes) else {
                continue
            }
            if let first = seen[identity] {
                let message = "SwiftCodeMetrics types \(first.description) and \(key.description) "
                    + "map to one identity; the second isn't stored"
                problems.append(FunctionCouplingMapper.Problem(file: "", line: 0, message: message))
                continue
            }
            seen[identity] = key
            identityOfEntry[index] = identity
            stored.append(Stored(entry: index, identity: identity))
            byKey[entry.module][key] = identity
            for record in entry.records {
                byRecord[record] = identity
            }
        }
        var entryOf: [[Int]] = syntax.modules.map { _ in [] }
        for (index, entry) in joined.entries.enumerated() {
            entryOf[entry.module].append(index)
        }
        for (record, factIndex) in joined.factOfRecord {
            let fact = joined.facts[factIndex]
            if let holder = fact.holder, let identity = identityOfEntry[entryOf[fact.module][holder]] {
                byRecord[record] = identity
            }
        }
    }

    /// These identities, keeping only the types in `kept`.
    func keeping(_ kept: Set<SyntaxTypeIdentity>) -> Self {
        var copy = self
        copy.stored = stored.filter { kept.contains($0.identity) }
        copy.byKey = byKey.map { keys in keys.filter { kept.contains($0.value) } }
        copy.byRecord = byRecord.filter { kept.contains($0.value) }
        return copy
    }

    /// The identity of `entry`, keyed `key`, read through `context`, or nil
    /// when it isn't stored: a group none of whose facts joined, or a
    /// nominal type with no record. A file-scope disagreement warns.
    private mutating func identity(
        of entry: SyntaxTypeJoin.Entry,
        key: TypeKey,
        in context: SyntaxCouplingBuilder.Context,
        fileScopedTypes: [String: Set<String>]
    ) -> SyntaxTypeIdentity? {
        let module = context.names.target(of: key.module)
        let path = key.path.joined(separator: ".")
        if entry.isGroup {
            guard entry.facts.contains(where: { context.joined.facts[$0].record != nil }) else {
                return nil
            }
            return SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .group, localTo: "")
        }
        guard let primary = entry.records.first.map({ context.placed.types[$0] }) else {
            return nil
        }
        let typeFile = TypeIdentity(primary, fileScopedTypes: fileScopedTypes[primary.file] ?? []).typeFile
        let isFileScoped = typeFile.isEmpty == false
        if (key.file != nil) != isFileScoped || (isFileScoped && key.file != primary.file) {
            problems.append(FunctionCouplingMapper.Problem(
                file: primary.file,
                line: primary.range.start.line,
                message: "SwiftCodeMetrics and SwiftStats disagree on whether \(path) is file-scoped"
            ))
        }
        return SyntaxTypeIdentity(
            module: module,
            typePath: path,
            typeFile: typeFile,
            kindClass: .nominal,
            localTo: entry.localTo
        )
    }
}
