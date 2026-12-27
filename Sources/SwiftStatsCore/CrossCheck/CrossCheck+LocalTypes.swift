//
//  CrossCheck+LocalTypes.swift
//  SwiftStatsCore
//
//  Rule 13 of the cross-check, `localTypePlacement` (M7b, design §6.3,
//  erratum E5, decided 2026-12-10): a local type's stored properties lie in
//  no record of the local type, so M7 counts their mentions from the
//  record or property holding the local type and credits that one's type,
//  while SwiftCodeMetrics credits the local type. An index-only edge A → B
//  is explained when a production syntax edge L → B exists, taken by full
//  identity before §6.2's merge, from a nominal local type L whose owner is
//  A. No mask bit is read, so member bits don't matter. The syntax-side
//  twin, a syntax-only edge L → B whose source key isn't shared and whose
//  one holder is local, is explained by an index edge from L's owner to B.
//  Referrers and cycles take the kind through §6.3.1's edge-item
//  derivations.
//
//  L's owner, the type M7 credits (step 11's review, finding 1):
//  1. when L's `localTo` record has a type path, the record's type: its
//     target, type path and type file;
//  2. otherwise, the innermost type record of L's target and file that
//     encloses L's primary type record, leaving out the primary records of
//     the types local to the same `localTo` (L's own path): when it is a
//     type's, the one key whose holders stand on it (a local type, for a
//     local type's method, or the type whose stored property's initial
//     value declares L); when it is an extension's, step 3;
//  3. otherwise, the first record up the `localTo` record's `parentKey`
//     chain with a type path (a nested function, in an extension's method
//     too);
//  4. otherwise, when step 2's innermost records are an extension's, the
//     type the extension names, as M7's `TypeOwnership` credits an
//     extension's head (the audit's findings 1 and 5): the nominal syntax
//     type, not local, of L's target whose type path is the record's name,
//     with the record's file as type file when one such type is
//     file-scoped there, else with none (a local type in an extension's
//     static stored property's initial value, or in a function nested
//     there); none when L's target has no such type (an extension of
//     another target's type, or of one outside the package);
//  5. otherwise none (a free function).
//

extension CrossCheck {
    /// A type record's target and file.
    struct RecordFile: Hashable {
        /// Its target.
        let module: String
        /// Its file.
        let file: String
    }

    /// What rule 13's steps 2 and 4 read: each nominal syntax type's
    /// primary type record, the keys whose holders stand on each record,
    /// the type records by target and file, the local types by `localTo`,
    /// and the keys of the nominal syntax types that aren't local.
    struct OwnerPlaces {
        /// Each nominal syntax type's primary type record.
        let primaries: [CrossCheckFacts.SyntaxType: CrossCheckFacts.TypeRecord]
        /// The keys whose holders have each record as primary record.
        let standing: [CrossCheckFacts.TypeRecord: Set<CrossCheckKey>]
        /// The type records, by target and file.
        let records: [RecordFile: [CrossCheckFacts.TypeRecord]]
        /// The nominal local syntax types, by `localTo`.
        let scopes: [String: [CrossCheckFacts.SyntaxType]]
        /// The keys of the nominal syntax types that aren't local.
        let nominals: Set<CrossCheckKey>
    }

    /// The nominal key of the type the function record `record` sits
    /// in; nil when it has no type path.
    static func typeKey(of record: CrossCheckFacts.FunctionType) -> CrossCheckKey? {
        guard let path = record.typePath, path.isEmpty == false else {
            return nil
        }
        return CrossCheckKey(
            module: record.module,
            typePath: path,
            typeFile: record.typeFile ?? "",
            kindClass: .nominal
        )
    }

    /// The type the extension record `record` names in its own target
    /// (step 4): the key among `nominals` with its target, its name as type
    /// path and its file as type file, else with no type file; nil when
    /// neither is there.
    static func extendedKey(of record: CrossCheckFacts.TypeRecord, nominals: Set<CrossCheckKey>) -> CrossCheckKey? {
        [record.file, ""].lazy
            .map { CrossCheckKey(module: record.module, typePath: record.name, typeFile: $0, kindClass: .nominal) }
            .first(where: nominals.contains)
    }

    /// The owner of each nominal local syntax type that has one; holders
    /// of one identity that disagree give it none.
    func localTypeOwners() -> [SyntaxTypeIdentity: CrossCheckKey] {
        let locals = facts.syntaxTypes.filter { type in
            type.identity.kindClass == .nominal && type.identity.localTo.isEmpty == false
        }
        guard locals.isEmpty == false else {
            return [:]
        }
        let starts = Dictionary(grouping: facts.typeRecords) { record in
            RecordPlace(module: record.module, file: record.file, line: record.range.start.line)
        }
        var primaries: [CrossCheckFacts.SyntaxType: CrossCheckFacts.TypeRecord] = [:]
        var standing: [CrossCheckFacts.TypeRecord: Set<CrossCheckKey>] = [:]
        for type in facts.syntaxTypes where type.identity.kindClass == .nominal {
            let key = facts.key(of: type.identity)
            if let primary = Self.primaryRecord(of: type, key: key, starts: starts) {
                primaries[type] = primary
                standing[primary, default: []].insert(key)
            }
        }
        let nominals = facts.syntaxTypes.filter { type in
            type.identity.kindClass == .nominal && type.identity.localTo.isEmpty
        }
        let places = OwnerPlaces(
            primaries: primaries,
            standing: standing,
            records: Dictionary(grouping: facts.typeRecords) { RecordFile(module: $0.module, file: $0.file) },
            scopes: Dictionary(grouping: locals, by: \.identity.localTo),
            nominals: Set(nominals.map { facts.key(of: $0.identity) })
        )
        var owners: [SyntaxTypeIdentity: Set<CrossCheckKey?>] = [:]
        for local in locals {
            owners[local.identity, default: []].insert(owner(of: local, places: places))
        }
        return owners.compactMapValues { found in
            found.count == 1 ? found.first.flatMap(\.self) : nil
        }
    }

    /// The owner of the nominal local syntax type `local` (steps 1–5).
    private func owner(of local: CrossCheckFacts.SyntaxType, places: OwnerPlaces) -> CrossCheckKey? {
        let scope = local.identity.localTo
        let record = facts.functionTypes[scope]
        if let record, let key = Self.typeKey(of: record) {
            return key
        }
        let innermost = innermostRecords(holding: local, places: places)
        let types = innermost.filter { $0.isExtension == false }
        if types.isEmpty == false {
            let keys = types.reduce(into: Set<CrossCheckKey>()) { $0.formUnion(places.standing[$1] ?? []) }
            return keys.count == 1 ? keys.first : nil
        }
        var walked: Set<String> = [scope]
        var parent = record?.parentKey
        while let key = parent, walked.insert(key).inserted, let enclosing = facts.functionTypes[key] {
            if let owner = Self.typeKey(of: enclosing) {
                return owner
            }
            parent = enclosing.parentKey
        }
        let extended = Set(innermost.compactMap { Self.extendedKey(of: $0, nominals: places.nominals) })
        return extended.count == 1 ? extended.first : nil
    }

    /// The innermost type records, all of one range, of `local`'s target
    /// and file that hold its primary type record, leaving out the primary
    /// records of the local types with its `localTo` (its own path); empty
    /// when it has no primary record or none holds it.
    private func innermostRecords(
        holding local: CrossCheckFacts.SyntaxType,
        places: OwnerPlaces
    ) -> [CrossCheckFacts.TypeRecord] {
        guard let primary = places.primaries[local] else {
            return []
        }
        let module = local.identity.module
        let path = Set((places.scopes[local.identity.localTo] ?? []).filter { $0.identity.module == module }
            .compactMap { places.primaries[$0] })
        let enclosing = (places.records[RecordFile(module: module, file: primary.file)] ?? [])
            .filter { other in
                path.contains(other) == false && other.range.start <= primary.range.start
                    && primary.range.end <= other.range.end
            }
        guard let start = enclosing.map(\.range.start).max(),
              let end = enclosing.filter({ $0.range.start == start }).map(\.range.end).min() else {
            return []
        }
        return enclosing.filter { $0.range.start == start && $0.range.end == end }
    }

    /// The pairs (A, B) of rule 13's index side: every production syntax
    /// edge from a nominal local type L to B, by full identity, with A
    /// L's owner.
    func localTypePlacements() -> Set<EdgeKey> {
        var found: Set<EdgeKey> = []
        for edges in syntaxEdges.values {
            for edge in edges where edge.source.kindClass == .nominal {
                if let owner = localOwners[edge.source] {
                    found.insert(EdgeKey(source: owner, target: facts.key(of: edge.target)))
                }
            }
        }
        return found
    }

    /// Whether the syntax-only edge `key` is rule 13's twin: its source key
    /// isn't shared, its one syntax holder is a local type L, and an index
    /// edge from L's owner reaches its target.
    func isLocalTwin(_ key: EdgeKey) -> Bool {
        guard isShared(key.source) == false, let holders = syntaxHolders[key.source], holders.count == 1,
              let owner = localOwners[holders[0].identity] else {
            return false
        }
        return indexEdges[EdgeKey(source: owner, target: key.target)] != nil
    }
}
