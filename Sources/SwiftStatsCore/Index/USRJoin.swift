//
//  USRJoin.swift
//  SwiftStatsCore
//
//  Gives the scan's records their USRs from the T1 build's index (M7,
//  design §3.1–§3.3, §3.5). Every definition occurrence read from a kept
//  or variant unit's record, in a scanned file that didn't change during
//  the scan, is skipped unless its symbol is function-like and explicit
//  (implicit definitions are compiler-made: Swift Testing's peers,
//  synthesized members, stored properties' accessors); otherwise it goes
//  to the innermost record whose stored range holds its line and UTF-8
//  column (the latest start, then the earliest end, then the key, in NFC
//  by its bytes, as placement breaks the tie), when that record's kind and
//  accessor kind are compatible. A shorthand subscript's getter, defined
//  at the `{`, becomes its subscript record's secondary accessor USR when
//  the subscript has no accessor records of its own (explicit `get`/`set`,
//  not a local computed property's getter nested in its body) and the
//  getter is an accessor of the subscript's USR. A record with several
//  distinct primary USRs keeps none, nor does any record sharing a USR
//  with another; both are listed as disagreements. A definition no record
//  takes is listed apart: a protocol requirement without a body (its
//  `childOf` relation names a protocol, or, for a property or subscript
//  requirement's getter or setter, its `childOf` or `accessorOf` relation
//  names a property or subscript whose own definition in the file is a
//  child of a protocol), wherever the protocol is declared, a function's
//  body included; a kind the innermost record doesn't match; or outside
//  every record. Code written in a freestanding macro's arguments
//  has no records (PRD §6.1a), so what is defined there, such as a type in
//  an exit test's closure, is outside every record too, not the function's
//  around it. An observer a macro moved is first put back where it was
//  written, with the functions in it (`USRJoin+Observers.swift`,
//  `USRJoin+ObserverBodies.swift`).
//
//  A record is read once, but each unit naming it files its occurrences
//  under that unit's main file (two files with one name and the same bytes
//  share a record), and a definition met twice through variant units
//  counts once.
//
//  Orders that decide a result (a record's earliest definition, a
//  subscript's first getter) compare texts in code point order
//  (`CodePointOrder`, M7 design §4). The innermost record's key tie is
//  the exception: it compares in NFC by its bytes, as `PositionPlacement`
//  does, since both state one rule (P6.4 guards that they agree). The
//  lists, which only list, compare keys, paths and USRs in NFC by their
//  bytes (`NFC`, decided 2026-12-08), the order the rest of the scan lists
//  in. Each comparator tells texts apart the way it orders them.
//

/// The scan's records joined to the index's definitions.
struct USRJoin {
    /// A function-like definition read from the index.
    struct Definition: Hashable {
        /// Its file, relative to the package root.
        let file: String
        /// Its line and UTF-8 column.
        let position: SourcePosition
        /// Its occurrence.
        let occurrence: IndexOccurrenceFact

        /// The definition as a listing of `kind`, keyed `key` when a
        /// record is concerned, for `subreason` when it has no record.
        func listing(_ kind: USRListing.Kind, key: String?, subreason: USRListing.Subreason?) -> USRListing {
            USRListing(
                kind: kind,
                subreason: subreason,
                usr: occurrence.usr.text,
                key: key,
                symbolKind: occurrence.kind,
                name: occurrence.name,
                file: file,
                line: position.line,
                column: position.column
            )
        }
    }

    /// What the definitions of one file give, before disagreements are
    /// settled.
    private struct Assignments {
        /// Each record's distinct primary USRs, with their first
        /// definition.
        var primaries: [String: [SpelledName: Definition]] = [:]
        /// Getters whose innermost record is a subscript, with its key.
        var getters: [(definition: Definition, key: String)] = []
        /// Definitions no compatible record takes.
        var withoutRecord: [USRListing] = []
        /// The distinct definitions assigned: file, position and USR.
        var joined: Set<[SpelledName]> = []
        /// The distinct implicit function-like definitions skipped.
        var implicit: Set<[SpelledName]> = []
        /// Every definition of any kind read, each once, by file.
        var positions: [String: [SourcePosition]] = [:]
    }

    /// The primary USRs once disagreements are settled.
    private struct Settled {
        /// Each record's primary USR, by key.
        var primary: [String: SpelledName] = [:]
        /// The definition behind each, by key.
        var definitions: [String: Definition] = [:]
        /// The records in a disagreement, by key.
        var inDisagreement: Set<String> = []
        /// The disagreements' listings.
        var listings: [USRListing] = []
    }

    /// The rule, as the `index` collector's `usr:` option states it.
    static let rule = "non-implicit function-like definitions to the innermost record holding the definition's "
        + "line and UTF-8 column, kind and subkind compatible, borrow and mutate accessors included; a shorthand "
        + "subscript's getter as its secondary accessor USR; none in a macro's arguments; no protocol "
        + "requirement; a willSet or didSet a macro moved to the property's twin, and the functions in it, where "
        + "they are written"

    /// Each record's primary USR, by key, records in a disagreement left
    /// out.
    let primary: [String: SpelledName]
    /// The definition behind each primary USR, by key.
    let primaryDefinitions: [String: Definition]
    /// Each shorthand subscript's secondary accessor USR, by key.
    let secondary: [String: SpelledName]
    /// The records in a disagreement, by key.
    let inDisagreement: Set<String>
    /// The disagreements, by kind, then key, then USR, keys and USRs in
    /// NFC by their bytes.
    let disagreements: [USRListing]
    /// The definitions with no record, by file, then position, then USR,
    /// files and USRs in NFC by their bytes.
    let withoutRecord: [USRListing]
    /// Every definition of any kind read, implicit ones included, each
    /// once, by file.
    let definitionPositions: [String: [SourcePosition]]
    /// How many distinct definitions were assigned, primary or secondary.
    let joinedCount: Int
    /// How many distinct implicit function-like definitions were skipped.
    let implicitCount: Int
    /// Each unit-read file's occurrences, as `occurrences(in:)` files
    /// them, kept for the coupling so it doesn't file them again, the
    /// observers macros moved put back.
    let filedOccurrences: [String: [IndexOccurrenceFact]]

    /// The join of `snapshot`'s definitions to `records`, those of `files`
    /// (the scanned files) that aren't among `changedFiles`;
    /// `macroArguments` are the ranges of each file's freestanding macros.
    init(
        snapshot: IndexSnapshot,
        records: [FunctionRecord],
        files: Set<String>,
        changedFiles: Set<String>,
        macroArguments: [String: [SourceSpan]]
    ) {
        let joinable = files.subtracting(changedFiles)
        let byFile = Dictionary(grouping: records.filter { joinable.contains($0.file) }, by: \.file)
        filedOccurrences = Self.puttingObserversBack(in: Self.occurrences(in: snapshot), records: byFile)
        var assignments = Self.assignments(of: filedOccurrences, to: byFile, files: joinable, macros: macroArguments)
        let settled = Self.settled(assignments.primaries)
        primary = settled.primary
        primaryDefinitions = settled.definitions
        inDisagreement = settled.inDisagreement
        disagreements = settled.listings
        secondary = Self.secondaries(
            &assignments,
            primary: settled.primary,
            hasAccessors: Self.subscriptsWithAccessors(records)
        )
        withoutRecord = assignments.withoutRecord.sorted(by: Self.placeOrder)
        definitionPositions = assignments.positions
        joinedCount = assignments.joined.count
        implicitCount = assignments.implicit.count
    }

    /// Each unit-read file's occurrences: every record a kept or variant
    /// unit names, filed under the unit's main file when it names that
    /// record alone, else under the record's own file; each record once
    /// per file.
    static func occurrences(in snapshot: IndexSnapshot) -> [String: [IndexOccurrenceFact]] {
        let records = Dictionary(snapshot.records.map { ($0.name, $0) }) { first, _ in first }
        var filed: Set<[String]> = []
        var occurrences: [String: [IndexOccurrenceFact]] = [:]
        for unit in snapshot.readUnits {
            for name in unit.records {
                guard let record = records[name] else {
                    continue
                }
                let file = unit.records.count == 1 && unit.path.isEmpty == false ? unit.path : record.path
                if filed.insert([name, file]).inserted {
                    occurrences[file, default: []].append(contentsOf: record.occurrences)
                }
            }
        }
        return occurrences
    }

    /// What the definitions among `filed` (each file's occurrences, as
    /// `occurrences(in:)` files them) give the records `byFile`: each
    /// definition met once (variant units can repeat one), its position
    /// noted, and the function-like ones in `joinable` files (scanned,
    /// unchanged) assigned or set aside, those in `macroArguments` to no
    /// record.
    private static func assignments(
        of filed: [String: [IndexOccurrenceFact]],
        to byFile: [String: [FunctionRecord]],
        files joinable: Set<String>,
        macros macroArguments: [String: [SourceSpan]]
    ) -> Assignments {
        var assignments = Assignments()
        for (file, occurrences) in filed.sorted(by: { $0.key < $1.key }) {
            let members = protocolMembers(in: occurrences)
            let arguments = macroArguments[file, default: []]
            var seen: Set<[SpelledName]> = []
            for occurrence in occurrences where occurrence.roles & IndexSymbolKind.Role.definition != 0 {
                let identity = [
                    occurrence.usr, SpelledName("\(occurrence.line)"), SpelledName("\(occurrence.column)"),
                    SpelledName("\(occurrence.kind)"), SpelledName("\(occurrence.subkind)"),
                    SpelledName("\(occurrence.roles)")
                ]
                guard seen.insert(identity).inserted else {
                    continue
                }
                let position = SourcePosition(line: occurrence.line, column: occurrence.column)
                assignments.positions[file, default: []].append(position)
                if joinable.contains(file), USRKinds.isFunctionLike(occurrence) {
                    assign(
                        Definition(file: file, position: position, occurrence: occurrence),
                        among: arguments.contains { $0.contains(position) } ? [] : byFile[file, default: []],
                        protocolMembers: members,
                        to: &assignments
                    )
                }
            }
        }
        return assignments
    }

    /// The secondary accessor USRs of `assignments`' getters, by subscript
    /// key: a getter whose subscript has no accessor records of its own
    /// (keys in `hasAccessors` have) and whose `accessorOf` relation names the
    /// subscript's `primary` USR, the first in source order; every other
    /// getter is set aside as an incompatible kind.
    private static func secondaries(
        _ assignments: inout Assignments,
        primary: [String: SpelledName],
        hasAccessors: Set<String>
    ) -> [String: SpelledName] {
        var secondaries: [String: SpelledName] = [:]
        for (definition, key) in assignments.getters.sorted(by: { precedes($0.definition, $1.definition) }) {
            let namesPrimary = definition.occurrence.relations.contains { relation in
                relation.roles & IndexSymbolKind.RelationRole.accessorOf != 0 && relation.usr == primary[key]
            }
            if hasAccessors.contains(key) == false, namesPrimary, secondaries[key] == nil {
                secondaries[key] = definition.occurrence.usr
                assignments.joined.insert(place(of: definition))
            } else {
                assignments.withoutRecord.append(definition.listing(.noRecord, key: key, subreason: .incompatibleKind))
            }
        }
        return secondaries
    }

    /// Assigns `definition` to the innermost compatible record among
    /// `records` (its file's), or notes why none takes it, a requirement
    /// judged by `protocolMembers` (its file's).
    private static func assign(
        _ definition: Definition,
        among records: [FunctionRecord],
        protocolMembers: Set<SpelledName>,
        to assignments: inout Assignments
    ) {
        let occurrence = definition.occurrence
        let place = Self.place(of: definition)
        guard occurrence.roles & IndexSymbolKind.Role.implicit == 0 else {
            assignments.implicit.insert(place)
            return
        }
        // Before the innermost record: a protocol can be declared in a
        // function, whose record its requirements would go to.
        guard isRequirement(occurrence, protocolMembers: protocolMembers) == false else {
            assignments.withoutRecord.append(definition.listing(.noRecord, key: nil, subreason: .requirement))
            return
        }
        guard let record = innermost(of: records, holding: definition.position) else {
            assignments.withoutRecord.append(definition.listing(.noRecord, key: nil, subreason: .outsideRecords))
            return
        }
        if USRKinds.isCompatible(record, with: occurrence) {
            let held = assignments.primaries[record.key, default: [:]][occurrence.usr]
            if held.map({ precedes(definition, $0) }) ?? true {
                assignments.primaries[record.key, default: [:]][occurrence.usr] = definition
            }
            assignments.joined.insert(place)
        } else if record.kind == .subscriptDeclaration, USRKinds.functionKinds.contains(occurrence.kind),
                  occurrence.subkind == IndexSymbolKind.Subkind.accessorGetter {
            assignments.getters.append((definition, record.key))
        } else {
            assignments.withoutRecord.append(
                definition.listing(.noRecord, key: record.key, subreason: .incompatibleKind)
            )
        }
    }

    /// The innermost of `records` whose range holds `position`: the one
    /// starting last, then ending first, then first by key in NFC by its
    /// bytes (`NFC.precedes`), the tie-break `PositionPlacement` uses, so
    /// the pick never depends on the order the records are listed in.
    static func innermost(of records: [FunctionRecord], holding position: SourcePosition) -> FunctionRecord? {
        records.filter { $0.range.contains(position) }.min { lhs, rhs in
            if lhs.range.start != rhs.range.start {
                return rhs.range.start < lhs.range.start
            }
            if lhs.range.end != rhs.range.end {
                return lhs.range.end < rhs.range.end
            }
            return NFC.precedes(lhs.key, rhs.key)
        }
    }

    /// The primary USRs once disagreements take theirs away, the
    /// definitions behind them, the records in a disagreement and its
    /// listings: a record with several USRs (a row per USR), then a USR on
    /// several records (a row per record), each kind by key, then USR, in
    /// NFC by their bytes, two spellings of one USR in code point order.
    /// Keys and USRs are dictionary keys, a key `==` another exactly when
    /// their NFC bytes are the same, so no two tie.
    private static func settled(_ primaries: [String: [SpelledName: Definition]]) -> Settled {
        var holders: [SpelledName: Set<String>] = [:]
        for (key, usrs) in primaries {
            for usr in usrs.keys {
                holders[usr, default: []].insert(key)
            }
        }
        var settled = Settled()
        for (key, usrs) in primaries.sorted(by: { NFC.precedes($0.key, $1.key) }) where usrs.count > 1 {
            settled.inDisagreement.insert(key)
            settled.listings += usrs.sorted { SpelledName.precedes($0.key, $1.key) }
                .map { $0.value.listing(.severalUSRs, key: key, subreason: nil) }
        }
        var shared: [USRListing] = []
        for (usr, keys) in holders where keys.count > 1 {
            settled.inDisagreement.formUnion(keys)
            shared += keys.compactMap { key in
                primaries[key]?[usr]?.listing(.sharedUSR, key: key, subreason: nil)
            }
        }
        settled.listings += shared.sorted { lhs, rhs in
            let left = lhs.key ?? ""
            let right = rhs.key ?? ""
            return left == right ? usrOrder(lhs, rhs) : NFC.precedes(left, right)
        }
        for (key, usrs) in primaries where settled.inDisagreement.contains(key) == false {
            if let (usr, definition) = usrs.first {
                settled.primary[key] = usr
                settled.definitions[key] = definition
            }
        }
        return settled
    }

    /// Whether `lhs` comes before `rhs` in source order, then by USR, file
    /// and USR in code point order: the order decides a record's primary
    /// definition and a subscript's secondary USR.
    private static func precedes(_ lhs: Definition, _ rhs: Definition) -> Bool {
        if lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars) == false {
            return CodePointOrder.precedes(lhs.file, rhs.file)
        }
        if lhs.position != rhs.position {
            return lhs.position < rhs.position
        }
        return CodePointOrder.precedes(lhs.occurrence.usr.text, rhs.occurrence.usr.text)
    }

    /// Whether the definition with no record `lhs` is listed before `rhs`:
    /// by file, then line and column, then USR, a missing USR read as "",
    /// file and USR in NFC by their bytes. `String`'s `==` is NFC equality,
    /// so the guard tells files apart as the order does.
    private static func placeOrder(_ lhs: USRListing, _ rhs: USRListing) -> Bool {
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        if (lhs.line, lhs.column) != (rhs.line, rhs.column) {
            return (lhs.line, lhs.column) < (rhs.line, rhs.column)
        }
        return usrOrder(lhs, rhs)
    }

    /// Whether `lhs` is listed before `rhs` by USR, a missing one read as
    /// "": in NFC by their bytes, two spellings of one in code point order.
    private static func usrOrder(_ lhs: USRListing, _ rhs: USRListing) -> Bool {
        SpelledName.precedes(SpelledName(lhs.usr ?? ""), SpelledName(rhs.usr ?? ""))
    }

    /// `definition`'s file, line, column and USR, which identify it.
    private static func place(of definition: Definition) -> [SpelledName] {
        [
            SpelledName(definition.file), SpelledName("\(definition.position.line)"),
            SpelledName("\(definition.position.column)"), definition.occurrence.usr
        ]
    }
}
