//
//  OccurrenceFacts.swift
//  SwiftStatsCore
//
//  One pass over the occurrences the kept and variant units' records hold
//  (M7, design §4), for the reference graph and type ownership: each
//  distinct occurrence once (variant units and shared records repeat
//  them), by file, files in order. It notes each definition's `childOf`
//  relation (an explicit definition's over an implicit one's), the targets
//  defining each USR, the explicit definitions of nominal types and every
//  extension's definition in the scanned files that didn't change, which
//  symbols override or witness which (`overrideOf`, implicit occurrences
//  included), the type each extension's head names (`extendedBy`), and the
//  reference occurrences in the scanned files that didn't change. For what
//  a call may run (`TestCallGraph`), it also notes the types that take each
//  override from where it is declared, each class's superclass, what each
//  symbol overrides, those the compiler made apart, and the protocols that
//  have extensions.
//

/// What the coupling reads from a snapshot's occurrences.
struct OccurrenceFacts {
    /// An occurrence with the file it was filed under.
    struct Located {
        /// The file, relative to the package root (or absolute outside it).
        let file: String
        /// The occurrence.
        let occurrence: IndexOccurrenceFact
    }

    /// The nominal type kinds: struct, class (actors too), enum, protocol.
    private static let nominalKinds: Set<Int> = [
        IndexSymbolKind.struct, IndexSymbolKind.class, IndexSymbolKind.enum, IndexSymbolKind.protocol
    ]

    /// The `childOf` relation of each USR's definition, by USR.
    private(set) var childOf: [SpelledName: IndexOccurrenceFact.Relation] = [:]
    /// The package targets whose files define each USR, by USR.
    private(set) var definitionTargets: [SpelledName: Set<String>] = [:]
    /// The explicit definitions of structs, classes, enums and protocols
    /// in the scanned files that didn't change, in file and occurrence
    /// order.
    private(set) var typeDefinitions: [Located] = []
    /// Each extension's first definition, by its USR.
    private(set) var extensionDefinitions: [SpelledName: Located] = [:]
    /// The symbols of the occurrences overriding or witnessing each USR,
    /// by the overridden USR.
    private(set) var overriding: [SpelledName: Set<SpelledName>] = [:]
    /// Every symbol of an occurrence with an `overrideOf` relation.
    private(set) var overridingSymbols: Set<SpelledName> = []
    /// The types, or their extensions, that take each overriding symbol for
    /// a requirement without declaring it, by its USR: `Square`, for the
    /// `area()` of an extension of `Rect`, in `struct Square: Rect`.
    private(set) var takers: [SpelledName: Set<SpelledName>] = [:]
    /// Each class's superclass, by the class's USR.
    private(set) var superclasses: [SpelledName: SpelledName] = [:]
    /// What each symbol overrides or witnesses, by its USR.
    private(set) var overridden: [SpelledName: Set<SpelledName>] = [:]
    /// The symbols the compiler defined that override others: the
    /// initialiser a class without any inherits, which it defines again.
    private(set) var implicitDefinitions: Set<SpelledName> = []
    /// The type each extension's head names, by the extension's USR.
    private(set) var extended: [SpelledName: SpelledName] = [:]
    /// The protocols an extension's head names.
    private(set) var extendedProtocols: Set<SpelledName> = []
    /// The distinct reference occurrences in the scanned files that didn't
    /// change, in file and occurrence order.
    private(set) var references: [Located] = []

    /// The facts of `occurrences` (by file, as `USRJoin.occurrences(in:)`
    /// files them), each file's target in `targets` (package targets
    /// only), definitions of types and references taken only from
    /// `joinable` files (scanned, unchanged).
    init(occurrences: [String: [IndexOccurrenceFact]], targets: [String: String], joinable: Set<String>) {
        for (file, held) in occurrences.sorted(by: { CodePointOrder.precedes($0.key, $1.key) }) {
            // Sized for the file up front: growing would hash every
            // occurrence, its relations included, again at each resize.
            var seen = Set<IndexOccurrenceFact>(minimumCapacity: held.count)
            for occurrence in held where seen.insert(occurrence).inserted {
                note(Located(file: file, occurrence: occurrence), target: targets[file], joinable: joinable)
            }
        }
    }

    /// Notes what `located`, in a file of `target`, gives.
    private mutating func note(_ located: Located, target: String?, joinable: Set<String>) {
        let occurrence = located.occurrence
        let usr = occurrence.usr
        let isReference = occurrence.roles & IndexSymbolKind.Role.reference != 0
        for relation in occurrence.relations {
            if relation.roles & IndexSymbolKind.RelationRole.overrideOf != 0 {
                overriding[relation.usr, default: []].insert(usr)
                overridden[usr, default: []].insert(relation.usr)
                overridingSymbols.insert(usr)
                noteImplicitOverride(occurrence)
            }
            if isReference, relation.roles & IndexSymbolKind.RelationRole.baseOf != 0,
               occurrence.kind == IndexSymbolKind.class {
                superclasses[relation.usr] = usr
            }
            let extends = relation.roles & IndexSymbolKind.RelationRole.extendedBy != 0
            if isReference, extends, extended[relation.usr] == nil {
                extended[relation.usr] = usr
                if occurrence.kind == IndexSymbolKind.protocol {
                    extendedProtocols.insert(usr)
                }
            }
        }
        if occurrence.roles & IndexSymbolKind.Role.definition != 0 {
            noteDefinition(located, target: target, joinable: joinable)
        }
        if isReference, joinable.contains(located.file) {
            references.append(located)
        }
    }

    /// Notes what the compiler made of `occurrence`, which overrides or
    /// witnesses another symbol: a symbol it defined, or a type that takes
    /// the symbol from elsewhere.
    private mutating func noteImplicitOverride(_ occurrence: IndexOccurrenceFact) {
        guard occurrence.roles & IndexSymbolKind.Role.implicit != 0 else {
            return
        }
        if occurrence.roles & IndexSymbolKind.Role.definition != 0 {
            implicitDefinitions.insert(occurrence.usr)
        }
        for relation in occurrence.relations where relation.roles & IndexSymbolKind.RelationRole.containedBy != 0 {
            takers[occurrence.usr, default: []].insert(relation.usr)
        }
    }

    /// Notes the definition `located`, in a file of `target`.
    private mutating func noteDefinition(_ located: Located, target: String?, joinable: Set<String>) {
        let occurrence = located.occurrence
        let usr = occurrence.usr
        let isImplicit = occurrence.roles & IndexSymbolKind.Role.implicit != 0
        if let target {
            definitionTargets[usr, default: []].insert(target)
        }
        let parent = occurrence.relations.first { $0.roles & IndexSymbolKind.RelationRole.childOf != 0 }
        if let parent, childOf[usr] == nil || isImplicit == false {
            childOf[usr] = parent
        }
        if joinable.contains(located.file), Self.nominalKinds.contains(occurrence.kind), isImplicit == false {
            typeDefinitions.append(located)
        }
        if occurrence.kind == IndexSymbolKind.extension, extensionDefinitions[usr] == nil {
            extensionDefinitions[usr] = located
        }
    }
}
