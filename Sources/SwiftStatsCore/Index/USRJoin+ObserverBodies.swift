//
//  USRJoin+ObserverBodies.swift
//  SwiftStatsCore
//
//  The functions written in an observer a macro moved (`USRJoin+Observers`,
//  issue 146). The index has them as it has the observer, only as implicit
//  definitions at the macro's attribute, but each says what it is declared
//  in. So a definition is that of the record in the same place, under the
//  same local types, of its name and parameter labels (as many parameters,
//  for an initializer or a subscript). When several records or several
//  definitions fit, as for two overloads that differ in their types only,
//  none is put back.
//

import Foundation

extension USRJoin {
    /// What tells the functions of an observer apart, but for their kind and
    /// parameters.
    private struct Place: Hashable {
        /// The USR of the function or observer around it.
        let parent: SpelledName
        /// The local types around it in there, outermost first, by name.
        let types: [SpelledName]
        /// Its name, or its property's.
        let name: SpelledName
    }

    /// The kinds of the types that can be declared in a function.
    private static let typeKinds: Set<Int> = [
        IndexSymbolKind.class, IndexSymbolKind.struct, IndexSymbolKind.enum, IndexSymbolKind.protocol
    ]
    /// What parts a record's key from its parent's.
    private static let keySeparator = " / "
    /// The types at the start of a key's segment. They end at the first
    /// `::`: the declaration can have one too, in a module selector. A name
    /// in backticks can hold anything else.
    private static var typePart: Regex<(Substring, types: Substring)> {
        /(?<types>(?:`[^`]*`|[^`: ])+)::/
    }
    /// One type of them.
    private static var typeName: Regex<Substring> {
        /`[^`]*`|[^`.]+/
    }

    /// `occurrences` (one file's) with each function written in one of
    /// `observers`, the records of those a macro moved by USR, put back
    /// where one of `records` (the file's) has it.
    static func puttingFunctionsBack(
        in occurrences: [IndexOccurrenceFact],
        of observers: [SpelledName: FunctionRecord],
        records: [FunctionRecord]
    ) -> [IndexOccurrenceFact] {
        guard observers.isEmpty == false else {
            return occurrences
        }
        let implicit = IndexSymbolKind.Role.definition | IndexSymbolKind.Role.implicit
        let moved = Dictionary(
            occurrences.filter { $0.roles & implicit == implicit }.map { ($0.usr, $0) }
        ) { first, _ in first }
        var definitions: [Place: [IndexOccurrenceFact]] = [:]
        for definition in moved.values where USRKinds.isFunctionLike(definition) {
            if let place = place(of: definition, among: moved) {
                definitions[place, default: []].append(definition)
            }
        }
        let children = Dictionary(grouping: records) { $0.parentKey ?? "" }
        var written: [SpelledName: FunctionRecord] = [:]
        // From the outermost in: a function's place names the one around it.
        var parents = observers.map { (usr: $0.key, record: $0.value) }
        while let parent = parents.popLast() {
            let inside = children[parent.record.key, default: []]
            for (place, functions) in Dictionary(grouping: inside, by: { Self.place(of: $0, in: parent.usr) }) {
                let candidates = definitions[place, default: []]
                for record in functions {
                    let fitting = candidates.filter { fits($0, record) }
                    if let definition = fitting.first, fitting.count == 1,
                       functions.filter({ fits(definition, $0) }).count == 1 {
                        written[definition.usr] = record
                        parents.append((definition.usr, record))
                    }
                }
            }
        }
        return occurrences.map { occurrence in
            guard occurrence.roles & implicit == implicit, let record = written[occurrence.usr] else {
                return occurrence
            }
            return explicit(occurrence, at: record, relations: occurrence.relations)
        }
    }

    /// The place of `definition`, by the definitions around it among
    /// `moved`, by USR; nil for one in no function.
    private static func place(
        of definition: IndexOccurrenceFact,
        among moved: [SpelledName: IndexOccurrenceFact]
    ) -> Place? {
        // An accessor's is its property's, or in its subscript.
        let owner = USRKinds.accessorOwners(of: definition).lazy.compactMap { moved[$0] }.first(where: isAccessible)
        if let owner, USRKinds.isFunctionLike(owner) {
            return Place(parent: owner.usr, types: [], name: SpelledName(subscriptName))
        }
        let named = owner ?? definition
        var types: [SpelledName] = []
        var around = parent(of: named)
        while let usr = around, let type = moved[usr], typeKinds.contains(type.kind) {
            types.insert(SpelledName(type.name), at: 0)
            around = parent(of: type)
        }
        let name = SpelledName(String(named.name.dropLast(parameters(named.name).count)))
        return around.map { Place(parent: $0, types: types, name: name) }
    }

    /// The place of `record`, declared in the function whose USR is `parent`.
    private static func place(of record: FunctionRecord, in parent: SpelledName) -> Place {
        let own = record.key.dropFirst((record.parentKey ?? "").count + keySeparator.count)
        // One in a property's initial value has the property's types first.
        let types = String(own).components(separatedBy: keySeparator).flatMap { segment in
            segment.prefixMatch(of: typePart)?.output.types.matches(of: typeName).map { String($0.output) } ?? []
        }
        return Place(
            parent: parent,
            types: types.map { SpelledName(unquoted($0)) },
            name: SpelledName(unquoted(record.name))
        )
    }

    /// Whether `definition` can be that of `record`, in the same place: of
    /// its kind, with its labels, or as many parameters where the key's
    /// labels aren't read.
    private static func fits(_ definition: IndexOccurrenceFact, _ record: FunctionRecord) -> Bool {
        guard USRKinds.isCompatible(record, with: definition) else {
            return false
        }
        let labels = parameters(definition.name)
        if record.kind == .function, let written = CandidateMapper.labels(inKey: record.key, name: record.name) {
            return written.filter { $0 != "`" } == labels
        }
        return record.parameterCount.map { $0 == labels.count { $0 == ":" } } ?? true
    }

    /// Whether `occurrence` has accessors: a variable, property or
    /// subscript.
    private static func isAccessible(_ occurrence: IndexOccurrenceFact) -> Bool {
        occurrence.kind == IndexSymbolKind.variable || USRKinds.isProperty(occurrence.kind)
    }

    /// The parameters in `name`: `(of:)` of `helper(of:)`, else empty.
    private static func parameters(_ name: String) -> Substring {
        guard name.hasSuffix(")"), let start = name.lastIndex(of: "(") else {
            return ""
        }
        return name[start...]
    }

    /// `name` without backticks around it.
    private static func unquoted(_ name: String) -> String {
        name.hasPrefix("`") ? String(name.dropFirst().dropLast()) : name
    }
}
