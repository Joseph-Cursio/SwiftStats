//
//  CrossCheckReferenceRun.swift
//  SwiftStatsCoreTests
//
//  One run of the reference over one set of facts: the lookups every
//  family shares, the member rules 1–5 (design §6.3; an extension group
//  skips them, C4) and rule 12's nesting families. The families are in the
//  `+Modules`, `+Edges`, `+Referrers` and `+Cycles` files.
//
//  Readings shared with the checker (m7b-07-checker.md):
//  - rule 1's "primary type record" is the type record, not an extension,
//    at the syntax type's stored file and line, `isLocal` when the type
//    has a `localTo` and not when it has none, whose name is the type's
//    path, or, when none has it, whose name ends in the path's last
//    component, the leftmost of them either way (design erratum E11);
//    "an enclosing type record" is any type record of that file whose
//    range holds it (reading 82);
//  - rule 3 applies to every nominal endpoint with no `typeIndex` row that
//    rules 1 and 2 leave (reading 73);
//  - a key's nesting families are (module, typeFile, the path's first
//    component), plus, for each local syntax type holding it, its `localTo`
//    record's (module, typeFile, the record's type path's first
//    component) and its rule 13 owner's (issue 55), and so on from the owner
//    outwards while one syntax type alone holds it (design erratum E17). Two
//    keys share a family when a member of one set and a
//    member of the other have the same module and outermost name and the
//    same type file or one of the two type files empty (reading 79, as
//    amended by design erratum E8: a private member of a family
//    is file-scoped, its outer type isn't).
//

/// The reference's work over one set of facts.
struct CrossCheckReferenceRun {
    /// The key type.
    typealias Key = CrossCheckReference.Key
    /// The kind type.
    typealias Kind = CrossCheckReference.Kind
    /// The item type.
    typealias Item = CrossCheckReference.Item

    /// One nesting family: a module, a type file and an outermost name.
    struct FamilyKey: Hashable {
        /// The module.
        let module: String
        /// The type file.
        let typeFile: String
        /// The outermost type's name.
        let outermost: String
    }

    /// The modules SwiftCodeMetrics' `ceAll` leaves out (design §6.2.1).
    static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]
    /// The modules the toolchain implies and the index never records (rule
    /// 8, as amended by design erratum E8).
    static let toolchainModules: Set<String> = ["SwiftShims", "Builtin"]

    /// The facts.
    let facts: CrossCheckReference.Facts
    /// The targets by name.
    let targets: [String: CrossCheckReference.Target]
    /// The syntax types holding each key.
    let syntaxHolders: [Key: [CrossCheckReference.SyntaxType]]
    /// The USRs holding each key.
    let indexHolders: [Key: Set<[UInt8]>]
    /// Each key as an item writes it (design erratum E14).
    let spellings: [Key: Key]
    /// The syntax types by identity.
    let types: [CrossCheckReference.Identity: CrossCheckReference.SyntaxType]
    /// The type records by file.
    let records: [String: [CrossCheckReference.TypeRecord]]
    /// Rule 13's owner of every local nominal syntax identity.
    private(set) var owners: [CrossCheckReference.Identity: Key?] = [:]

    /// The local types around a local syntax type by a stored property, one
    /// property in another (rule 12).
    private(set) var surroundings: [CrossCheckReference.Identity: Set<Key>] = [:]

    /// A run over `facts`.
    init(facts: CrossCheckReference.Facts) {
        self.facts = facts
        targets = Dictionary(facts.targets.map { ($0.name, $0) }) { first, _ in first }
        syntaxHolders = Dictionary(grouping: facts.syntaxTypes) { $0.identity.key }
        indexHolders = facts.indexTypes.reduce(into: [:]) { holders, row in
            holders[row.key, default: []].insert(Array(row.usr.utf8))
        }
        spellings = CrossCheckReference.spellings(facts)
        types = Dictionary(facts.syntaxTypes.map { ($0.identity, $0) }) { first, _ in first }
        records = Dictionary(grouping: facts.typeRecords) { $0.file }
        owners = localOwners()
        surroundings = localSurroundings()
    }

    /// Whether `lhs` comes before `rhs`: family, kind, side, then the key
    /// by code points.
    static func precedes(_ lhs: Item, _ rhs: Item) -> Bool {
        let noSide = CrossCheckReference.Side.allCases.count
        let left = [lhs.family.rank, lhs.kind.rank, lhs.side?.rank ?? noSide]
        let right = [rhs.family.rank, rhs.kind.rank, rhs.side?.rank ?? noSide]
        if left != right {
            return left.lexicographicallyPrecedes(right)
        }
        return lhs.key.lexicographicallyPrecedes(rhs.key) { first, second in
            first.unicodeScalars.lexicographicallyPrecedes(second.unicodeScalars)
        }
    }

    /// Every item, sorted.
    func items() -> [Item] {
        let pairs = pairItems()
        let edges = edgeSets()
        var found = pairs.map(\.item) + valueItems(pairs: pairs) + Array(edges.items.values)
        found += referrerItems(edges: edges) + cycleItems(edges: edges) + testModuleItems(edges: edges)
        return found.sorted(by: Self.precedes)
    }

    /// `key`'s parts as an item's key spells them.
    func parts(_ key: Key) -> [String] {
        (spellings[key] ?? key).parts
    }

    /// Whether `module` is a test target.
    func isTest(_ module: String) -> Bool {
        targets[module]?.isTest ?? false
    }

    /// Whether `module` is a plugin target.
    func isPlugin(_ module: String) -> Bool {
        targets[module]?.isPlugin ?? false
    }

    /// Whether more than one syntax type, or more than one USR, holds `key`.
    func isShared(_ key: Key) -> Bool {
        (syntaxHolders[key]?.count ?? 0) > 1 || (indexHolders[key]?.count ?? 0) > 1
    }

    /// Rules 1–5 that apply to `key` as a nominal endpoint or member.
    func memberRules(_ key: Key) -> [Kind] {
        guard !key.isGroup else {
            return []
        }
        let indexed = indexHolders[key] != nil
        let rules: [(applies: Bool, kind: Kind)] = [
            (!indexed && isUnderIfConfig(key), .buildConfiguration),
            (isPlugin(key.module), .pluginTarget),
            (!indexed, .noIndexValue),
            (syntaxHolders[key] == nil, .noSyntaxValue),
            (isShared(key), .identityShared)
        ]
        return rules.filter(\.applies).map(\.kind)
    }

    /// Whether a syntax type holding `key` has a primary type record, or a
    /// type record enclosing it, with an `ifConfig` (rule 1).
    func isUnderIfConfig(_ key: Key) -> Bool {
        (syntaxHolders[key] ?? []).contains { holder in
            guard let primary = primaryRecord(of: holder) else {
                return false
            }
            return (records[primary.file] ?? []).contains { record in
                record.hasIfConfig && record.start <= primary.start && primary.end <= record.end
            }
        }
    }

    /// `holder`'s primary type record (design §2.3: its file and line;
    /// §3.4: only a local type has local records, and it has no others;
    /// erratum E11: the type's own name before its last component alone).
    func primaryRecord(of holder: CrossCheckReference.SyntaxType) -> CrossCheckReference.TypeRecord? {
        let path = holder.identity.key.typePath
        let last = CrossCheckReference.components(of: path).last
        let isLocal = !holder.identity.localTo.isEmpty
        let onLine = (records[holder.file] ?? []).filter { record in
            record.module == holder.identity.key.module && record.start.line == holder.line
                && !record.isExtension && record.isLocal == isLocal
        }
        let named = onLine.filter { $0.name == path }
        let alike = onLine.filter { CrossCheckReference.components(of: $0.name).last == last }
        return (named.isEmpty ? alike : named).min { $0.start.column < $1.start.column }
    }

    /// `key`'s syntax nesting families (rule 12).
    func families(of key: Key) -> Set<FamilyKey> {
        nest(of: key).reduce(into: declaringFamilies(of: key)) { found, around in
            found.insert(FamilyKey(module: around.module, typeFile: around.typeFile, outermost: around.outermost))
            if syntaxHolders[around]?.count == 1 {
                found.formUnion(declaringFamilies(of: around))
            }
        }
    }

    /// `key` and the types around it, outwards: each round adds the owners
    /// and the surrounding types of what the last one found, until none is
    /// new. Past `key`, only a type one syntax type holds leads on.
    private func nest(of key: Key) -> Set<Key> {
        var found: Set<Key> = [key]
        var last = found
        while !last.isEmpty {
            let leading = last.filter { $0 == key || syntaxHolders[$0]?.count == 1 }
            let around = leading.flatMap { type in
                (syntaxHolders[type] ?? []).flatMap { holder in
                    [owners[holder.identity].flatMap(\.self)].compactMap(\.self)
                        + Array(surroundings[holder.identity] ?? [])
                }
            }
            last = Set(around).subtracting(found)
            found.formUnion(last)
        }
        return found
    }

    /// The families of the functions the local syntax types holding `key`
    /// are declared in.
    private func declaringFamilies(of key: Key) -> Set<FamilyKey> {
        var found: Set<FamilyKey> = []
        for holder in syntaxHolders[key] ?? [] where !holder.identity.localTo.isEmpty {
            guard let function = facts.functionTypes[holder.identity.localTo], let path = function.typePath,
                  !path.isEmpty else {
                continue
            }
            let outermost = CrossCheckReference.names(of: path)[0]
            found.insert(FamilyKey(module: function.module, typeFile: function.typeFile, outermost: outermost))
        }
        return found
    }

    /// Whether `first` and `second` are in one syntax nesting family.
    func shareFamily(_ first: Key, _ second: Key) -> Bool {
        let theirs = families(of: second)
        return families(of: first).contains { mine in
            theirs.contains { other in
                mine.module == other.module && mine.outermost == other.outermost
                    && (mine.typeFile == other.typeFile || mine.typeFile.isEmpty || other.typeFile.isEmpty)
            }
        }
    }

    /// An item.
    func item(
        _ family: CrossCheckReference.Family,
        _ side: CrossCheckReference.Side?,
        _ kind: Kind,
        _ key: [String]
    ) -> Item {
        Item(family: family, side: side, kind: kind, key: key)
    }
}
