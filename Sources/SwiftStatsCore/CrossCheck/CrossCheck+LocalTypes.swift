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
//  A. M7 credits L itself with its functions, though. So when M7 has the
//  edge L → B too, L may name B in those alone, and A's edge must have a
//  mention that L's declaration can hold, a plain one or an attribute's
//  name; one of default arguments, qualifiers or members alone is A's own
//  (erratum E17). When M7 has no such edge, no mask bit is read: A was
//  credited with L's mention, whatever its form. The syntax-side twin, a
//  syntax-only edge L → B whose source key isn't shared and whose one
//  holder is local, is explained by an index edge from L's owner to B.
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
//     value declares L), except that a local type O whose stored property
//     declares L, in its initial value or its attributes, gives O's own
//     owner, since O's stored properties lie in no record of O either, or
//     O when it has none by step 5 (issue 189); when it is an
//     extension's, step 3;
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
//  5. otherwise, when L is nested in another local type and in no function
//     and no other type, but in top-level code or a global's initial value
//     or attributes, the outermost local type around it, which is all M7
//     has to credit;
//  6. otherwise none (a free function; a local type of step 5's places that
//     isn't nested in another).
//
//  In step 2's exception L is still in O's nesting family (rule 12), and in
//  that of the local type whose stored property declares O, and so on, so
//  these are kept beside the owner.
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

        /// The local types whose primary record is among `records`.
        func locals(on records: [CrossCheckFacts.TypeRecord]) -> [CrossCheckFacts.SyntaxType] {
            scopes.values.joined().filter { type in
                primaries[type].map(records.contains) == true
            }
        }
    }

    /// A local type's owner, and the types around it by a stored property.
    private struct Ownership {
        /// The type M7 credits with its stored properties.
        let owner: CrossCheckKey?
        /// The local type whose stored property declares it, the one whose
        /// stored property declares that, and so on.
        var surroundings: Set<CrossCheckKey> = []
    }

    /// The mentions a local type's own declaration can hold where M7 credits
    /// its owner.
    private static let declarationSites: TypeEdgeMask = [.sitePlain, .siteAttributeName]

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

    /// Whether `localTo` is a stored property's initial value or its
    /// attributes, by its last part: `… = <initializer>` or
    /// `… <attributes>`, before any file and `#if`. A type's own attributes
    /// (`Host::<attributes>`) and an enum case's default value
    /// (`case name <default>`) aren't.
    static func isStoredProperty(_ localTo: String) -> Bool {
        let scope = withoutRawNames(localTo)
        let last = scope.range(of: " / ", options: .backwards).map { scope[$0.upperBound...] } ?? scope[...]
        return last.contains(" = <initializer>") || last.contains(" <attributes>")
    }

    /// Whether `localTo` is a file's top-level code, or the initial value
    /// or attributes of a global when no type is around it: a type local to
    /// it is in no declaration M7 could credit instead.
    static func isOutsideDeclarations(_ localTo: String) -> Bool {
        let scope = withoutRawNames(localTo)
        return scope.contains(" / ") == false && (isStoredProperty(scope) || scope.contains("::<top-level code>"))
    }

    /// `localTo` without the names in backticks, which can hold any of the
    /// signs its parts are told by.
    private static func withoutRawNames(_ localTo: String) -> String {
        localTo.replacing(/`[^`]*`/, with: "")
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

    /// The owner of each nominal local syntax type that has one, and the
    /// local types around each by a stored property; holders of one
    /// identity that disagree on either give it none.
    func localTypeOwners() -> (
        owners: [SyntaxTypeIdentity: CrossCheckKey],
        surroundings: [SyntaxTypeIdentity: Set<CrossCheckKey>]
    ) {
        let locals = facts.syntaxTypes.filter { type in
            type.identity.kindClass == .nominal && type.identity.localTo.isEmpty == false
        }
        guard locals.isEmpty == false else {
            return ([:], [:])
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
        var surroundings: [SyntaxTypeIdentity: Set<Set<CrossCheckKey>>] = [:]
        for local in locals {
            let found = ownership(of: local, places: places, inside: [])
            owners[local.identity, default: []].insert(found.owner)
            surroundings[local.identity, default: []].insert(found.surroundings)
        }
        return (
            owners.compactMapValues { $0.count == 1 ? $0.first.flatMap(\.self) : nil },
            surroundings.compactMapValues { $0.count == 1 ? $0.first : nil }
        )
    }

    /// The owner of the nominal local syntax type `local` (steps 1–6), and
    /// the types around it, asked for one that `local`'s stored property
    /// declares when `inside`, the types asked for before, isn't empty.
    private func ownership(
        of local: CrossCheckFacts.SyntaxType,
        places: OwnerPlaces,
        inside: Set<CrossCheckFacts.SyntaxType>
    ) -> Ownership {
        let scope = local.identity.localTo
        let record = facts.functionTypes[scope]
        if let record, let key = Self.typeKey(of: record) {
            return Ownership(owner: key)
        }
        let innermost = innermostRecords(holding: local, places: places)
        let types = innermost.filter { $0.isExtension == false }
        if types.isEmpty == false {
            let keys = types.reduce(into: Set<CrossCheckKey>()) { $0.formUnion(places.standing[$1] ?? []) }
            guard keys.count == 1, let key = keys.first else {
                return Ownership(owner: nil)
            }
            let around = Self.isStoredProperty(scope) ? places.locals(on: types) : []
            guard around.isEmpty == false else {
                return Ownership(owner: key)
            }
            return ownership(inPropertyOf: around, key: key, places: places, inside: inside.union([local]))
        }
        if let owner = ownerAround(record, innermost: innermost, places: places) {
            return Ownership(owner: owner)
        }
        let outermost = innermost.isEmpty ? outermostLocal(around: local, places: places) : nil
        return Ownership(owner: outermost == facts.key(of: local.identity) ? nil : outermost)
    }

    /// The owner of a local type that a stored property of the local types
    /// `types`, all of the key `key`, declares: theirs, or `key` when they
    /// are outside every function and type, nested in nothing. Records of
    /// one range can hold each other's types, so one of `inside` gives
    /// none.
    private func ownership(
        inPropertyOf types: [CrossCheckFacts.SyntaxType],
        key: CrossCheckKey,
        places: OwnerPlaces,
        inside: Set<CrossCheckFacts.SyntaxType>
    ) -> Ownership {
        var owners: Set<CrossCheckKey?> = []
        var surroundings: Set<CrossCheckKey> = [key]
        for type in types {
            guard inside.contains(type) == false else {
                owners.insert(nil)
                continue
            }
            let found = ownership(of: type, places: places, inside: inside)
            let isOutside = innermostRecords(holding: type, places: places).isEmpty
            owners.insert(found.owner ?? (isOutside ? outermostLocal(around: type, places: places) : nil))
            surroundings.formUnion(found.surroundings)
        }
        return Ownership(owner: owners.count == 1 ? owners.first.flatMap(\.self) : nil, surroundings: surroundings)
    }

    /// The outermost of the local types with `local`'s `localTo` whose
    /// primary record holds `local`'s, `local` among them, when `localTo`
    /// is outside every declaration (step 5); nil elsewhere, and when two
    /// keys stand on that record.
    private func outermostLocal(around local: CrossCheckFacts.SyntaxType, places: OwnerPlaces) -> CrossCheckKey? {
        guard Self.isOutsideDeclarations(local.identity.localTo), let primary = places.primaries[local] else {
            return nil
        }
        let holding = (places.scopes[local.identity.localTo] ?? []).filter { other in
            guard other.identity.module == local.identity.module, let record = places.primaries[other] else {
                return false
            }
            return record.file == primary.file && record.range.start <= primary.range.start
                && primary.range.end <= record.range.end
        }
        let start = holding.compactMap { places.primaries[$0]?.range.start }.min()
        let keys = Set(holding.filter { places.primaries[$0]?.range.start == start }.map { facts.key(of: $0.identity) })
        return keys.count == 1 ? keys.first : nil
    }

    /// Steps 3 and 4 for a local type whose `localTo` names `record`, the
    /// record of a function without a type path, if any, and which the
    /// extensions' records `innermost` hold, if any do.
    private func ownerAround(
        _ record: CrossCheckFacts.FunctionType?,
        innermost: [CrossCheckFacts.TypeRecord],
        places: OwnerPlaces
    ) -> CrossCheckKey? {
        var walked: Set<String> = []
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
    /// L's owner; but not where the index has the edge L → B too and A's
    /// has no mention that L's declaration can hold (erratum E17).
    func localTypePlacements() -> Set<EdgeKey> {
        var found: Set<EdgeKey> = []
        for edges in syntaxEdges.values {
            for edge in edges where edge.source.kindClass == .nominal {
                guard let owner = localOwners[edge.source] else {
                    continue
                }
                let target = facts.key(of: edge.target)
                let placed = EdgeKey(source: owner, target: target)
                let isOwn = indexEdges[EdgeKey(source: facts.key(of: edge.source), target: target)] != nil
                    && indexEdges[placed]?.mask.isDisjoint(with: Self.declarationSites) == true
                if isOwn == false {
                    found.insert(placed)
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
