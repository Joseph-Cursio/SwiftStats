//
//  USRJoin+Observers.swift
//  SwiftStatsCore
//
//  The `willSet` and `didSet` observers a macro moved. `@Observable` gives
//  each stored property `coins` a twin, `_coins`, and moves `coins`'s
//  observers to it. The index then holds them only as implicit definitions
//  of `_coins`'s, at the macro's attribute, and what they call as theirs.
//  Before the join, each is put back: an explicit definition where the
//  observer was written, an accessor of the property it was written on. So
//  the join gives its USR to the record there, and a write of `coins` is a
//  reference to it, as for any other observer.
//
//  The twin is an implicit property of the same type, named as the written
//  one after `_`. The record is the first observer of the kind and the
//  property's name after the property's own definition, a member of a type:
//  a local variable of that name in the initial value has no type path.
//  `USRJoin+ObserverBodies` puts back the functions written in it.
//

extension USRJoin {
    /// The subkinds of observers.
    private static let observerSubkinds: Set<Int> = [
        IndexSymbolKind.Subkind.swiftAccessorWillSet, IndexSymbolKind.Subkind.swiftAccessorDidSet
    ]

    /// `filed` (each file's occurrences) with each observer a macro moved
    /// put back where one of the file's `records` has it written.
    static func puttingObserversBack(
        in filed: [String: [IndexOccurrenceFact]],
        records: [String: [FunctionRecord]]
    ) -> [String: [IndexOccurrenceFact]] {
        records.reduce(into: filed) { filed, held in
            filed[held.key] = filed[held.key].map { puttingObserversBack(in: $0, records: held.value) }
        }
    }

    /// `occurrences` (one file's) with each observer a macro moved put back
    /// where one of `records` (the file's) has it written.
    private static func puttingObserversBack(
        in occurrences: [IndexOccurrenceFact],
        records: [FunctionRecord]
    ) -> [IndexOccurrenceFact] {
        guard occurrences.contains(where: isMovedObserver) else {
            return occurrences
        }
        let properties = occurrences.filter { occurrence in
            occurrence.roles & IndexSymbolKind.Role.definition != 0 && USRKinds.isProperty(occurrence.kind)
        }
        var observers: [SpelledName: FunctionRecord] = [:]
        let observed = occurrences.map { occurrence in
            guard isMovedObserver(occurrence), let property = written(occurrence, among: properties),
                  let record = record(of: occurrence, on: property, among: records) else {
                return occurrence
            }
            observers[occurrence.usr] = record
            return explicit(
                occurrence,
                at: record,
                relations: [
                    IndexOccurrenceFact.Relation(
                        roles: IndexSymbolKind.RelationRole.childOf | IndexSymbolKind.RelationRole.accessorOf,
                        usr: property.usr,
                        name: property.name,
                        kind: property.kind,
                        subkind: property.subkind,
                        properties: property.properties
                    )
                ]
            )
        }
        return puttingFunctionsBack(in: observed, of: observers, records: records)
    }

    /// `occurrence`, an implicit definition, as an explicit one where
    /// `record` starts, with `relations`.
    static func explicit(
        _ occurrence: IndexOccurrenceFact,
        at record: FunctionRecord,
        relations: [IndexOccurrenceFact.Relation]
    ) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: record.range.start.line,
            column: record.range.start.column,
            roles: occurrence.roles & ~IndexSymbolKind.Role.implicit,
            usr: occurrence.usr,
            name: occurrence.name,
            kind: occurrence.kind,
            subkind: occurrence.subkind,
            properties: occurrence.properties,
            relations: relations
        )
    }

    /// Whether `occurrence` is an observer's implicit definition: the
    /// compiler makes none itself, so a macro did.
    private static func isMovedObserver(_ occurrence: IndexOccurrenceFact) -> Bool {
        let roles = IndexSymbolKind.Role.definition | IndexSymbolKind.Role.implicit
        return occurrence.roles & roles == roles && observerSubkinds.contains(occurrence.subkind)
    }

    /// The property `observer` was written on: the one of `properties` whose
    /// name after `_`, in the same type, is that of the one it is an accessor
    /// of. Names are told apart by their bytes, as Swift does.
    private static func written(
        _ observer: IndexOccurrenceFact,
        among properties: [IndexOccurrenceFact]
    ) -> IndexOccurrenceFact? {
        let twins = USRKinds.accessorOwners(of: observer)
        guard let twin = properties.first(where: { twins.contains($0.usr) }),
              let type = parent(of: twin) else {
            return nil
        }
        return properties.first { property in
            isImplicit(property) == false && SpelledName("_" + property.name) == SpelledName(twin.name)
                && parent(of: property) == type
        }
    }

    /// The record of `observer`, written on `property`, among `records`.
    private static func record(
        of observer: IndexOccurrenceFact,
        on property: IndexOccurrenceFact,
        among records: [FunctionRecord]
    ) -> FunctionRecord? {
        let start = SourcePosition(line: property.line, column: property.column)
        return records.filter { record in
            record.typePath != nil && SpelledName(record.name) == SpelledName(property.name)
                && start < record.range.start && USRKinds.isCompatible(record, with: observer)
        }
        .min { $0.range.start < $1.range.start }
    }

    /// Whether the compiler, not the source, defines `occurrence`.
    private static func isImplicit(_ occurrence: IndexOccurrenceFact) -> Bool {
        occurrence.roles & IndexSymbolKind.Role.implicit != 0
    }

    /// The USR of what `occurrence` is declared in.
    static func parent(of occurrence: IndexOccurrenceFact) -> SpelledName? {
        occurrence.relations.first { $0.roles & IndexSymbolKind.RelationRole.childOf != 0 }?.usr
    }
}
