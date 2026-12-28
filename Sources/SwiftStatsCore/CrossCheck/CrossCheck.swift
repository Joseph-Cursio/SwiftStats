//
//  CrossCheck.swift
//  SwiftStatsCore
//
//  The cross-check of the syntax side against M7's index side (M7b, design
//  §6, D4, D6): a pure function of stored facts (`CrossCheckFacts`). When a
//  "not compared" reason applies (§6.5) the block holds only it. Otherwise
//  each family's two sets are compared (§6.2: module pairs, module values,
//  type edges, `caWithinModule` referrers, cycles; the test targets' syntax
//  edges counted apart), every one-sided member is an item, and each item
//  takes the first kind in the fixed list (`CrossCheckKind`) whose rule
//  applies (§6.3), with §6.3.1's derivations for referrers, module values
//  and cycles. Types are compared by `CrossCheckKey`; where several syntax
//  types or USRs share a key, as two local types of one function do, their
//  facts merge under it and the key is `identityShared`. Rules 1–5 read
//  only nominal keys: an extension group never has an index row, so it
//  skips them (C4).
//
//  Readings where §6 leaves room, shared with the independent checker
//  (`Scripts/coupling-check.py crosscheck`, step 7 readings 71–86): rule 3
//  is a catch-all for a nominal key with no `typeIndex` row once rules 1
//  and 2 pass; rule 1's primary record, which rule 13's owner reads too,
//  is the non-extension type record at the syntax type's file and line,
//  local exactly when the type is, named as its path, or, when none is,
//  whose last name component is its path's, the leftmost (erratum E11);
//  rule 12's nesting families are
//  (target, file, outermost name), with a local type's enclosing function
//  record's and its rule 13 owner's too, and those of the local types
//  whose stored properties it is in (erratum E16), and two meet when
//  target and name agree and their files do or one is empty (design §6.3,
//  erratum E8);
//  test targets' syntax cycles are out of scope, as their edges are.
//

/// One cross-check run over a set of facts.
struct CrossCheck {
    /// One item, with its sort key.
    struct Listed {
        /// The item.
        let item: CrossCheckItem
        /// Its family's, kind's and side's places (design §6.7).
        let ranks: [Int]
        /// Its sort key after family, kind and side.
        let order: [CrossCheckOrder]
    }

    /// A one-sided module pair item, as the module values read it.
    struct PairItem: Hashable {
        /// The importing target.
        let fromModule: String
        /// The imported module.
        let toModule: String
        /// The side holding it.
        let side: CrossCheckSide
        /// Its kind.
        let kind: CrossCheckKind
    }

    /// An edge by its endpoints' keys.
    struct EdgeKey: Hashable {
        /// The referring type.
        let source: CrossCheckKey
        /// The referenced type.
        let target: CrossCheckKey
    }

    /// A syntax nesting family (rule 12): a target, a file (empty when
    /// not file-scoped) and an outermost type name.
    struct NestingFamily: Hashable {
        /// Its target.
        let module: String
        /// Its file; empty when not file-scoped.
        let file: String
        /// Its outermost type's name.
        let outermost: String

        /// Whether `self` and `other` are one family: the same target and
        /// name, and the same file or one of the two not file-scoped.
        func meets(_ other: Self) -> Bool {
            module == other.module && outermost == other.outermost
                && (file == other.file || file.isEmpty || other.file.isEmpty)
        }
    }

    /// A type record's start: where a syntax type looks for its primary
    /// record.
    struct RecordPlace: Hashable {
        /// Its target.
        let module: String
        /// Its file.
        let file: String
        /// Its start line.
        let line: Int
    }

    /// The modules SwiftCodeMetrics' `ceAll` leaves out (§6.2.1).
    static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]
    /// The modules the toolchain implies, whose imports the index never
    /// records (rule 8).
    static let toolchainModules: Set<String> = ["SwiftShims", "Builtin"]
    /// The option lead of M7b's index rule.
    static let edgesLead = "edges:"

    /// The facts compared.
    let facts: CrossCheckFacts
    /// The targets, by name.
    let targets: [String: CrossCheckFacts.Target]
    /// The syntax types holding each key.
    let syntaxHolders: [CrossCheckKey: [CrossCheckFacts.SyntaxType]]
    /// Each syntax type, by identity.
    let syntaxTypes: [SyntaxTypeIdentity: CrossCheckFacts.SyntaxType]
    /// The USRs holding each key.
    let indexHolders: [CrossCheckKey: Set<SpelledName>]
    /// Each key as the block writes it (design erratum E14).
    let spellings: [CrossCheckKey: CrossCheckKey]
    /// The nominal keys with no `typeIndex` row whose holders' primary
    /// records, or a record enclosing one, sit under an `#if` (rule 1).
    let underIfConfig: Set<CrossCheckKey>
    /// The items so far.
    var items: [Listed] = []
    /// The agreements so far, by family.
    var agreements: [CrossCheckFamily: Int] = [:]
    /// The syntax pairs left out.
    var excluded = CrossCheckReport.Excluded(selfPairs: 0, implicitModulePairs: 0)
    /// The one-sided module pair items.
    var pairItems: [PairItem] = []
    /// The index's merged type edges, by key.
    var indexEdges: [EdgeKey: MergedIndexEdge] = [:]
    /// The syntax side's production edges, by key, each key's edges.
    var syntaxEdges: [EdgeKey: [CrossCheckFacts.SyntaxEdge]] = [:]
    /// Each one-sided edge item's side and kind, by key.
    var edgeKinds: [EdgeKey: (side: CrossCheckSide, kind: CrossCheckKind)] = [:]
    /// Each nominal local syntax type's owner, the type M7 credits with
    /// its stored properties' mentions (rules 12 and 13,
    /// `CrossCheck+LocalTypes`).
    var localOwners: [SyntaxTypeIdentity: CrossCheckKey] = [:]
    /// The local types around each nominal local syntax type that a local
    /// type's stored property declares, one property in another (rule 12).
    var localSurroundings: [SyntaxTypeIdentity: Set<CrossCheckKey>] = [:]
    /// The index edges `localTypePlacement` explains: (A, B) where a local
    /// type owned by A has a production syntax edge to B (rule 13).
    var localPlacements: Set<EdgeKey> = []
    /// The syntax edges of each test target.
    var testEdges: [String: Int] = [:]

    /// A run over `facts`, its lookups built.
    init(facts: CrossCheckFacts) {
        self.facts = facts
        targets = Dictionary(facts.targets.map { ($0.name, $0) }) { first, _ in first }
        let grouped = Dictionary(grouping: facts.syntaxTypes) { facts.key(of: $0.identity) }
        syntaxHolders = grouped
        syntaxTypes = Dictionary(facts.syntaxTypes.map { ($0.identity, $0) }) { first, _ in first }
        var holders: [CrossCheckKey: Set<SpelledName>] = [:]
        for row in facts.indexTypes {
            holders[facts.key(of: row), default: []].insert(SpelledName(row.usr))
        }
        indexHolders = holders
        spellings = Self.spellings(facts)
        let unindexed = grouped.filter { key, _ in
            key.isGroup == false && holders[key] == nil
        }
        underIfConfig = Self.underIfConfig(unindexed, records: facts.typeRecords)
    }

    /// The cross-check of `facts`.
    static func make(_ facts: CrossCheckFacts) -> CrossCheckReport {
        if let reason = notCompared(facts) {
            return .notCompared(reason)
        }
        var run = Self(facts: facts)
        run.comparePairs()
        run.compareValues()
        run.compareEdges()
        run.compareReferrers()
        run.compareCycles()
        run.listTestModules()
        return run.report()
    }

    /// The first "not compared" reason that applies to `facts` (§6.5); nil
    /// when the sides are compared.
    static func notCompared(_ facts: CrossCheckFacts) -> CrossCheckNotCompared? {
        if facts.schemaVersion < SignalRequirement.firstM7Schema {
            return CrossCheckNotCompared(reason: .predatesM7, text: CrossCheckNotCompared.predatesM7Text)
        }
        guard let run = facts.indexRun else {
            return .indexAbsent
        }
        guard run.state == .ran else {
            return .needsIndex(run)
        }
        if facts.indexTypes.isEmpty, facts.moduleEdges.isEmpty {
            return CrossCheckNotCompared(reason: .noIndexRows, text: CrossCheckNotCompared.noIndexRowsText)
        }
        guard run.options.contains(where: { $0.hasPrefix(edgesLead) }) else {
            return CrossCheckNotCompared(reason: .indexPredatesM7b, text: CrossCheckNotCompared.indexPredatesM7bText)
        }
        return nil
    }

    /// The keys of `holders` whose primary records, or a type record of
    /// the same file enclosing one, have an `ifConfig` (rule 1).
    private static func underIfConfig(
        _ holders: [CrossCheckKey: [CrossCheckFacts.SyntaxType]],
        records: [CrossCheckFacts.TypeRecord]
    ) -> Set<CrossCheckKey> {
        let starts = Dictionary(grouping: records) { record in
            RecordPlace(module: record.module, file: record.file, line: record.range.start.line)
        }
        let conditional = Dictionary(grouping: records.filter(\.hasIfConfig), by: \.file)
        var found: Set<CrossCheckKey> = []
        for (key, types) in holders {
            for holder in types {
                guard let primary = primaryRecord(of: holder, key: key, starts: starts) else {
                    continue
                }
                let enclosed = (conditional[primary.file] ?? []).contains { record in
                    record.range.start <= primary.range.start && primary.range.end <= record.range.end
                }
                if primary.hasIfConfig || enclosed {
                    found.insert(key)
                }
            }
        }
        return found
    }

    /// The primary type record of `holder`: of the records at its file and
    /// line that aren't extensions and are local exactly when it is (design
    /// §3.4), the leftmost whose name is its key's path; when there is
    /// none, the leftmost whose name's last component is the path's (a type
    /// nested in an extension, whose record is named by the extension as
    /// spelled).
    static func primaryRecord(
        of holder: CrossCheckFacts.SyntaxType,
        key: CrossCheckKey,
        starts: [RecordPlace: [CrossCheckFacts.TypeRecord]]
    ) -> CrossCheckFacts.TypeRecord? {
        let place = RecordPlace(module: key.module, file: holder.file, line: holder.line)
        let candidates = (starts[place] ?? [])
            .filter { record in
                record.isExtension == false && record.isLocal != holder.identity.localTo.isEmpty
                    && CrossCheckKey.innermost(of: record.name) == key.innermost
            }
            .sorted { $0.range.start.column < $1.range.start.column }
        return candidates.first { $0.name == key.typePath } ?? candidates.first
    }

    /// Whether `module` is a test target.
    func isTest(_ module: String) -> Bool {
        targets[module]?.isTest ?? false
    }

    /// Whether `module` is a plugin target.
    func isPlugin(_ module: String) -> Bool {
        targets[module]?.isPlugin ?? false
    }

    /// Whether more than one syntax type, or more than one USR, holds
    /// `key`.
    func isShared(_ key: CrossCheckKey) -> Bool {
        (syntaxHolders[key]?.count ?? 0) > 1 || (indexHolders[key]?.count ?? 0) > 1
    }

    /// Rules 1–5 for a nominal endpoint or member; none for an extension
    /// group (C4).
    func memberKinds(_ key: CrossCheckKey) -> [CrossCheckKind] {
        guard key.isGroup == false else {
            return []
        }
        let indexed = indexHolders[key] != nil
        var found: [CrossCheckKind] = []
        if indexed == false, underIfConfig.contains(key) {
            found.append(.buildConfiguration)
        }
        if isPlugin(key.module) {
            found.append(.pluginTarget)
        }
        if indexed == false {
            found.append(.noIndexValue)
        }
        if syntaxHolders[key] == nil {
            found.append(.noSyntaxValue)
        }
        if isShared(key) {
            found.append(.identityShared)
        }
        return found
    }

    /// `key`'s endpoint, the only place the block takes a key's texts from:
    /// its one spelling, its local function when exactly one syntax type
    /// holds it and that one is local, and how many hold it when several
    /// syntax types or USRs do.
    func endpoint(_ key: CrossCheckKey) -> CrossCheckEndpoint {
        let holders = syntaxHolders[key] ?? []
        let count = max(holders.count, indexHolders[key]?.count ?? 0)
        let only = holders.count == 1 ? holders[0].identity.localTo : ""
        let spelled = spellings[key] ?? key
        return CrossCheckEndpoint(
            module: spelled.module,
            typePath: spelled.typePath,
            typeFile: spelled.typeFile,
            kindClass: key.kindClass,
            localTo: only.isEmpty ? nil : only,
            sharedBy: count > 1 ? count : nil
        )
    }

    /// The sort parts of `key`'s endpoint.
    func order(of key: CrossCheckKey) -> [CrossCheckOrder] {
        CrossCheckOrder.listed(endpoint(key).parts)
    }

    /// Whether `first` and `second` share a syntax nesting family (rule
    /// 12): the same target and outermost name, and the same file or one
    /// of them not file-scoped (a private member of a family is), counting
    /// a local type's enclosing function record's and its owner's too.
    func shareFamily(_ first: CrossCheckKey, _ second: CrossCheckKey) -> Bool {
        let others = families(of: second)
        return families(of: first).contains { family in
            others.contains(where: family.meets)
        }
    }

    /// The nesting families of `key`: its own, each local holder's
    /// enclosing function record's, its owner's (rule 13), since a type
    /// declared in an initial value has no enclosing function record, and
    /// that of the local type whose stored property declares it; and those
    /// of each of these types in turn, since a local type's family is that
    /// of the outermost type around it. A type that several syntax types
    /// could be leads no further.
    private func families(of key: CrossCheckKey) -> Set<NestingFamily> {
        var found: Set<NestingFamily> = []
        var seen: Set<CrossCheckKey> = [key]
        var next = [key]
        while let type = next.popLast() {
            found.insert(NestingFamily(module: type.module, file: type.typeFile, outermost: type.outermost))
            let holders = syntaxHolders[type] ?? []
            guard type == key || holders.count == 1 else {
                continue
            }
            for holder in holders where holder.identity.localTo.isEmpty == false {
                found.formUnion(enclosingFamily(of: holder.identity))
                var around = localSurroundings[holder.identity] ?? []
                if let owner = localOwners[holder.identity] {
                    around.insert(owner)
                }
                next += around.filter { seen.insert($0).inserted }
            }
        }
        return found
    }

    /// The nesting family of the type whose function the local syntax type
    /// `identity` is declared in; empty when its record names none.
    private func enclosingFamily(of identity: SyntaxTypeIdentity) -> Set<NestingFamily> {
        guard let enclosing = facts.functionTypes[identity.localTo], let path = enclosing.typePath,
              path.isEmpty == false else {
            return []
        }
        let outermost = CrossCheckKey.outermost(of: path)
        return [NestingFamily(module: enclosing.module, file: enclosing.typeFile ?? "", outermost: outermost)]
    }

    /// Lists `detail` as an item of `kind`, ordered by `key`, then
    /// `position`.
    mutating func add(
        _ kind: CrossCheckKind,
        _ detail: CrossCheckItem.Detail,
        key: [CrossCheckOrder],
        position: [CrossCheckOrder]
    ) {
        let item = CrossCheckItem(kind: kind, detail: detail)
        let ranks = [item.family.rank, kind.rank, CrossCheckSide.rank(item.side)]
        items.append(Listed(item: item, ranks: ranks, order: key + position))
    }

    /// The block: agreements per family, the left-out pairs and the items
    /// in design §6.7's order.
    func report() -> CrossCheckReport {
        let sorted = items.sorted { lhs, rhs in
            if lhs.ranks != rhs.ranks {
                return lhs.ranks.lexicographicallyPrecedes(rhs.ranks)
            }
            return CrossCheckOrder.precedes(lhs.order, rhs.order)
        }
        return CrossCheckReport(
            notCompared: nil,
            agreements: CrossCheckFamily.agreeing.map { .init(family: $0, count: agreements[$0] ?? 0) },
            excluded: excluded,
            items: sorted.map(\.item)
        )
    }
}
