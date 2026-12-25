//
//  TypeOwnership.swift
//  SwiftStatsCore
//
//  The package's types in the T1 build's index and what owns each
//  declaration (M7, design §4.3). A type is a struct, class (actors
//  included), enum or protocol whose explicit definition lies in a scanned
//  file that didn't change, named by its USR and placed on the innermost
//  type record holding the definition when it is that record's own: its
//  kind and name match, and no type of the record is defined at another
//  position (several USRs at one, when two targets build the file). A type
//  in a test target isn't a production type. An extension is placed
//  on the innermost extension record holding its definition. A
//  declaration's owning type: a package type owns itself; an extension is
//  owned by the package type its head names (`extendedBy`), and by none
//  when it extends a type the package doesn't declare; anything else
//  follows its definition's `childOf` chain to the first of those, so a
//  nested type's members belong to the nested type and an extension's
//  members to the extended type. A type is nested in the first package
//  type its definition's parents lead to, past any without a type record
//  (one a macro wrote), and in the types that one is nested in, when they
//  are in one target: however an extension spells the type it
//  extends (`Core.Plain`, a typealias, `Box<Int>`, backticks left out), the
//  index names the type itself. A definition that is no type record's own
//  (a type inside a macro's closure, which the scan doesn't measure, with
//  or without a type around the macro) is kept apart, for the index
//  collector's warning.
//

/// The package's types and the owners of declarations.
struct TypeOwnership {
    /// A package type.
    struct PackageType {
        /// Its USR.
        let usr: SpelledName
        /// Its identity, from its type record.
        let identity: TypeIdentity
        /// The index of its type record in the scan's type records.
        let record: Int
        /// Its target.
        let module: String
        /// Whether its target isn't a test target.
        let isProduction: Bool
    }

    /// The rule, as the `index` collector's `types:` option states it.
    static let rule = "package-declared nominal types by USR, each on the type record of its own kind, name and "
        + "position; an extension's members belong to the package type its head extends, none for an external type; "
        + "fan-in by distinct referring types or free functions per target; cycles over "
        + "production types without type-to-nested-type edges, nesting by the index's childOf, an "
        + "extension as the type its head extends"

    /// Each index kind a type record's kind matches (actors are classes in
    /// the index).
    private static let indexKinds: [TypeKind: Int] = [
        .actor: IndexSymbolKind.class,
        .classType: IndexSymbolKind.class,
        .enumType: IndexSymbolKind.enum,
        .protocolType: IndexSymbolKind.protocol,
        .structType: IndexSymbolKind.struct
    ]

    /// The package types, by USR.
    let types: [SpelledName: PackageType]
    /// The scan's type records.
    let records: [TypeRecord]
    /// The type definitions that are no type record's own, in definition
    /// order (by file, position, USR, then kind).
    let unplaced: [OccurrenceFacts.Located]
    /// Each type record's identity, by index.
    private let identities: [TypeIdentity]
    /// The type records of each file, by index.
    private let recordsByFile: [String: [Int]]
    /// The package type placed on each type record, by index.
    private let typeOfRecord: [Int: SpelledName]
    /// The extension placed on each extension record, by index.
    private let extensionOfRecord: [Int: SpelledName]
    /// Each declaration's owning type, by USR; absent when it has none.
    private let owners: [SpelledName: SpelledName]
    /// The package types of its target each package type is nested in, by
    /// USR; absent when there are none.
    private let enclosing: [SpelledName: Set<SpelledName>]

    /// The types and owners `facts` give, placed on `records` (the scan's
    /// type records, each file's file-scoped types in `fileScopedTypes`),
    /// a type in one of `testModules` not a production type; extensions
    /// placed only in `joinable` files (scanned, unchanged).
    init(
        facts: OccurrenceFacts,
        records: [TypeRecord],
        fileScopedTypes: [String: FileScopedPaths],
        testModules: Set<String>,
        joinable: Set<String>
    ) {
        self.records = records
        let named = records.map { TypeIdentity($0, fileScopedTypes: fileScopedTypes[$0.file] ?? []) }
        identities = named
        recordsByFile = Dictionary(grouping: records.indices) { records[$0].file }
        var placed: [SpelledName: PackageType] = [:]
        var typeRecords: [Int: SpelledName] = [:]
        var positions: [Int: SourcePosition] = [:]
        var missed: [OccurrenceFacts.Located] = []
        for located in facts.typeDefinitions.sorted(by: Self.definitionOrder) {
            let occurrence = located.occurrence
            guard placed[occurrence.usr] == nil else {
                continue
            }
            let position = SourcePosition(line: occurrence.line, column: occurrence.column)
            let innermost = Self.innermost(in: located.file, at: position, records: records, byFile: recordsByFile)
            guard let index = innermost, Self.names(records[index], occurrence),
                  positions[index, default: position] == position else {
                missed.append(located)
                continue
            }
            positions[index] = position
            placed[occurrence.usr] = PackageType(
                usr: occurrence.usr,
                identity: named[index],
                record: index,
                module: records[index].module,
                isProduction: testModules.contains(records[index].module) == false
            )
            if typeRecords[index] == nil {
                typeRecords[index] = occurrence.usr
            }
        }
        types = placed
        typeOfRecord = typeRecords
        unplaced = missed
        extensionOfRecord = Self.extensions(facts, records: records, byFile: recordsByFile, joinable: joinable)
        owners = Self.owners(facts, types: placed)
        enclosing = Self.enclosing(facts, types: placed, records: records)
    }

    /// Whether `lhs` comes before `rhs`: by file, position, USR, then kind,
    /// file and USR in code point order. Files and USRs are told apart by
    /// their scalars, as the order compares them: `String`'s `!=` reads a
    /// Hangul syllable and final jamo (`"\u{AC00}\u{11A8}"`) as `"\u{AC01}"`,
    /// which code point order puts apart, and the sort would then follow
    /// its input. Not private, for tests: the facts file definitions by
    /// file in a `String`-keyed dictionary, so two such spellings of one
    /// file never reach the sort through them.
    static func definitionOrder(_ lhs: OccurrenceFacts.Located, _ rhs: OccurrenceFacts.Located) -> Bool {
        let left = lhs.occurrence
        let right = rhs.occurrence
        if lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars) == false {
            return CodePointOrder.precedes(lhs.file, rhs.file)
        }
        if (left.line, left.column) != (right.line, right.column) {
            return (left.line, left.column) < (right.line, right.column)
        }
        if left.usr != right.usr {
            return CodePointOrder.precedes(left.usr.text, right.usr.text)
        }
        return left.kind < right.kind
    }

    /// Whether `occurrence`, a type's definition, is of `record`'s kind and
    /// has its name: the last of its type path, without backticks, as the
    /// index writes it, compared by its bytes. Of a type inside a macro's
    /// closure `record` is the type around the macro.
    private static func names(_ record: TypeRecord, _ occurrence: IndexOccurrenceFact) -> Bool {
        let name = EscapedPath.bareComponents(of: record.name).last ?? record.name
        return indexKinds[record.kind] == occurrence.kind && name.utf8.elementsEqual(occurrence.name.utf8)
    }

    /// The innermost of `records` in `file` (indices `byFile`) holding
    /// `position`, of `kind` when given: the one starting last, then
    /// ending first, then first by type path.
    private static func innermost(
        in file: String,
        at position: SourcePosition,
        records: [TypeRecord],
        byFile: [String: [Int]],
        kind: TypeKind? = nil
    ) -> Int? {
        byFile[file, default: []]
            .filter { records[$0].range.contains(position) && (kind == nil || records[$0].kind == kind) }
            .min { lhs, rhs in
                let left = records[lhs]
                let right = records[rhs]
                if left.range.start != right.range.start {
                    return right.range.start < left.range.start
                }
                if left.range.end != right.range.end {
                    return left.range.end < right.range.end
                }
                return CodePointOrder.precedes(left.name, right.name)
            }
    }

    /// The extension placed on each extension record of `records` (indices
    /// by file `byFile`): extensions taken by USR, each on the innermost
    /// extension record holding its definition in a `joinable` file, the
    /// first by USR keeping a record.
    private static func extensions(
        _ facts: OccurrenceFacts,
        records: [TypeRecord],
        byFile: [String: [Int]],
        joinable: Set<String>
    ) -> [Int: SpelledName] {
        var placed: [Int: SpelledName] = [:]
        let extensions = facts.extensionDefinitions.sorted { CodePointOrder.precedes($0.key.text, $1.key.text) }
        for (usr, located) in extensions
        where joinable.contains(located.file) {
            let position = SourcePosition(line: located.occurrence.line, column: located.occurrence.column)
            if let index = innermost(
                in: located.file,
                at: position,
                records: records,
                byFile: byFile,
                kind: .extensionDeclaration
            ), placed[index] == nil {
                placed[index] = usr
            }
        }
        return placed
    }

    /// Each declaration's owning type among `types`, by USR, for every USR
    /// `facts` gives a parent, every type and every extension.
    private static func owners(
        _ facts: OccurrenceFacts,
        types: [SpelledName: PackageType]
    ) -> [SpelledName: SpelledName] {
        var symbols = Set(facts.childOf.keys)
        symbols.formUnion(types.keys)
        symbols.formUnion(facts.extensionDefinitions.keys)
        var found: [SpelledName: SpelledName] = [:]
        for usr in symbols {
            var current: SpelledName? = usr
            var walked: Set<SpelledName> = []
            while let symbol = current, walked.insert(symbol).inserted {
                if types[symbol] != nil {
                    found[usr] = symbol
                    break
                }
                if facts.extensionDefinitions[symbol] != nil {
                    if let head = facts.extended[symbol], types[head] != nil {
                        found[usr] = head
                    }
                    break
                }
                current = facts.childOf[symbol]?.usr
            }
        }
        return found
    }

    /// The package types of its target each of `types` is nested in, by
    /// USR: the first its definition's parents lead to, then that type's
    /// own, and so on out.
    private static func enclosing(
        _ facts: OccurrenceFacts,
        types: [SpelledName: PackageType],
        records: [TypeRecord]
    ) -> [SpelledName: Set<SpelledName>] {
        let outer = { (usr: SpelledName) -> SpelledName? in
            guard let type = types[usr], isInBody(records[type.record]) == false else {
                return nil
            }
            return holder(of: usr, facts, types: types)
        }
        var found: [SpelledName: Set<SpelledName>] = [:]
        for (usr, type) in types {
            var walked: Set<SpelledName> = [usr]
            var current = outer(usr)
            while let holder = current, walked.insert(holder).inserted {
                if types[holder]?.module == type.module {
                    found[usr, default: []].insert(holder)
                }
                current = outer(holder)
            }
        }
        return found
    }

    /// The first of `types` the parents of `usr`'s definition lead to, an
    /// extension leading to the type it extends. One in between that is no
    /// package type, such as a type a macro wrote, which has no type record,
    /// leads on to its own parent.
    private static func holder(
        of usr: SpelledName,
        _ facts: OccurrenceFacts,
        types: [SpelledName: PackageType]
    ) -> SpelledName? {
        var walked: Set<SpelledName> = []
        var current = facts.childOf[usr]?.usr
        while let symbol = current, walked.insert(symbol).inserted {
            if types[symbol] != nil {
                return symbol
            }
            let isExtension = facts.extensionDefinitions[symbol] != nil
            current = isExtension ? facts.extended[symbol] : facts.childOf[symbol]?.usr
        }
        return nil
    }

    /// Whether `record` is a type declared straight in a function, an
    /// accessor or an initial value, so nested in no type: its path starts
    /// afresh there. The index can't say so itself, since it files a type in
    /// a stored property's initial value under the property's type.
    private static func isInBody(_ record: TypeRecord) -> Bool {
        record.isLocal && EscapedPath.components(of: record.name).count == 1
    }

    /// The owning package type of the declaration `usr`; nil when it has
    /// none.
    func owner(of usr: SpelledName) -> SpelledName? {
        owners[usr]
    }

    /// The owning package type of the type record at `index`: the type
    /// placed on it, or for an extension record its extension's owner.
    func owner(ofRecord index: Int) -> SpelledName? {
        if records[index].kind == .extensionDeclaration {
            return extensionOfRecord[index].flatMap(owner(of:))
        }
        return typeOfRecord[index]
    }

    /// The identity of the type record at `index`.
    func identity(ofRecord index: Int) -> TypeIdentity {
        identities[index]
    }

    /// The innermost type record of `file` holding `position`, of any kind.
    func innermostRecord(in file: String, at position: SourcePosition) -> Int? {
        Self.innermost(in: file, at: position, records: records, byFile: recordsByFile)
    }

    /// Whether one of the package types `first` and `second` is nested in
    /// the other, both in one target, as the index nests them: a `private`
    /// type nested in a plain one counts, though only the inner one is
    /// file-scoped, and so does one in an extension that spells its type
    /// another way than the declaration does.
    func isNested(_ first: SpelledName, _ second: SpelledName) -> Bool {
        enclosing[first]?.contains(second) == true || enclosing[second]?.contains(first) == true
    }
}
