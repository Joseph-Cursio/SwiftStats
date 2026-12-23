//
//  TestCallGraph+Reader.swift
//  SwiftStatsCore
//
//  Reads the references of the test targets' code for `TestCallGraph`: what
//  holds each one, and what it refers to.
//

extension TestCallGraph {
    /// A method or property a call of another may run in its place.
    private struct Overrider {
        /// Its symbol.
        let usr: SpelledName
        /// The types whose values run it; empty when the index gives
        /// none.
        let types: Set<SpelledName>
    }

    /// Reads one reference at a time.
    struct Reader {
        /// The accessors that only watch a property's value change.
        private static let observers: Set<String> = ["willSet", "didSet"]

        /// Finds containers and the records of a symbol.
        let resolver: ReferenceResolver
        /// What a call of each symbol met so far may run in its place.
        private var overriders: [SpelledName: [Overrider]] = [:]

        /// The snapshot's facts.
        var facts: OccurrenceFacts {
            resolver.input.facts
        }

        /// A reader of `input`'s references.
        init(_ input: ReferenceGraph.Input) {
            resolver = ReferenceResolver(input)
        }

        /// The outermost function around the record `key`, itself when it
        /// isn't nested.
        private func outermost(_ key: String) -> String {
            var current = key
            var walked: Set<String> = []
            while walked.insert(current).inserted, let parent = resolver.recordsByKey[current]?.parentKey {
                current = parent
            }
            return current
        }

        /// The type the symbol `usr` is a member of, the extended one for
        /// an extension's, whether or not the package declares it; nil at
        /// top level.
        private func type(of usr: SpelledName) -> SpelledName? {
            var current = usr
            var walked: Set<SpelledName> = []
            while walked.insert(current).inserted, let parent = facts.childOf[current] {
                if let head = facts.extended[parent.usr] {
                    return head
                }
                if TestCallGraph.typeKinds.contains(parent.kind) {
                    return parent.usr
                }
                current = parent.usr
            }
            return nil
        }

        /// The methods and properties overriding or witnessing `usr`,
        /// directly or through one another.
        private func overriding(_ usr: SpelledName) -> Set<SpelledName> {
            var found: Set<SpelledName> = []
            var pending = [usr]
            while let next = pending.popLast() {
                pending += facts.overriding[next, default: []].filter { found.insert($0).inserted }
            }
            return found
        }

        /// Whether the class `type`, or a superclass of it, is in `types`.
        private func inherits(_ type: SpelledName, from types: Set<SpelledName>) -> Bool {
            var current: SpelledName? = type
            var walked: Set<SpelledName> = []
            while let next = current, walked.insert(next).inserted {
                if types.contains(next) {
                    return true
                }
                current = facts.superclasses[next]
            }
            return false
        }

        /// Whether `usr` is a protocol's requirement.
        private func isRequirement(_ usr: SpelledName) -> Bool {
            facts.childOf[usr]?.kind == IndexSymbolKind.protocol
        }

        /// Whether `occurrence` is a `super.f()`, which runs only the
        /// superclass's method: a call of a class's instance method that
        /// isn't dispatched. A static call of anything else can still run
        /// another type's (`T.make()`, `T()`), and an actor's requirement
        /// may be called without the role.
        private func isSuperCall(_ occurrence: IndexOccurrenceFact) -> Bool {
            occurrence.kind == IndexSymbolKind.instanceMethod
                && occurrence.roles & IndexSymbolKind.Role.call != 0
                && occurrence.roles & IndexSymbolKind.Role.dynamic == 0
                && isRequirement(occurrence.usr) == false
        }

        /// What a call of `usr` may run in its place, each with the types
        /// whose values run it: the one declaring it, unless that is a
        /// protocol, which has no values of its own; those that take it from
        /// there for a requirement; and the classes inheriting it with no
        /// nearer one between. The compiler has a class take what its
        /// superclass declares for a requirement even when the class
        /// overrides it, so a taker with a declaring class at or above it
        /// inherits from the nearest instead.
        private func overriders(of usr: SpelledName) -> [Overrider] {
            let found = overriding(usr)
            var typesOf: [SpelledName: Set<SpelledName>] = [:]
            var byType: [SpelledName: Set<SpelledName>] = [:]
            for overrider in found {
                if let type = type(of: overrider), facts.extendedProtocols.contains(type) == false {
                    typesOf[overrider, default: []].insert(type)
                    byType[type, default: []].insert(overrider)
                }
            }
            let declaring = Set(byType.keys)
            for overrider in found {
                let takers = facts.takers[overrider, default: []].map { facts.extended[$0] ?? $0 }
                for taker in takers where inherits(taker, from: declaring) == false {
                    typesOf[overrider, default: []].insert(taker)
                    byType[taker, default: []].insert(overrider)
                }
            }
            for subclass in found.isEmpty ? [] : Array(facts.superclasses.keys) where byType[subclass] == nil {
                var current = subclass
                var walked: Set<SpelledName> = []
                while walked.insert(current).inserted, let parent = facts.superclasses[current] {
                    current = parent
                    if let inherited = byType[parent] {
                        inherited.forEach { typesOf[$0, default: []].insert(subclass) }
                        break
                    }
                }
            }
            return found.map { Overrider(usr: $0, types: typesOf[$0, default: []]) }
        }

        /// The symbol the source declares that a reference to `usr` means:
        /// for an initialiser a class inherits, which the compiler defines
        /// again for it, the superclass's.
        private func declared(_ usr: SpelledName) -> SpelledName {
            var current = usr
            var walked: Set<SpelledName> = []
            while walked.insert(current).inserted, facts.implicitDefinitions.contains(current),
                  let inherited = facts.overridden[current]?.first(where: { isRequirement($0) == false }) {
                current = inherited
            }
            return current
        }

        /// The records of `usr` itself that a reference with `roles` names.
        private func own(_ usr: SpelledName, roles: UInt64) -> [FunctionRecord] {
            resolver.targets(of: usr, roles: roles)
                .filter { $0.via == .direct }
                .compactMap { resolver.recordsByKey[$0.key] }
        }

        /// The records a reference to `usr` with `roles` names: its own,
        /// and, for a property that only watches the one it overrides
        /// (`didSet`), that one's, however far up it is.
        private func records(named usr: SpelledName, roles: UInt64) -> [FunctionRecord] {
            var found: [FunctionRecord] = []
            var pending = [declared(usr)]
            var walked: Set<SpelledName> = []
            while let next = pending.popLast() {
                guard walked.insert(next).inserted else {
                    continue
                }
                found += own(next, roles: roles)
                let kinds = own(next, roles: 0).map(\.accessorKind)
                if kinds.isEmpty == false, kinds.allSatisfy({ $0.map(Self.observers.contains) ?? false }) {
                    pending += facts.overridden[next, default: []].filter { isRequirement($0) == false }
                }
            }
            return found
        }

        /// The function or property holding the reference `located`; nil
        /// when none does (an inheritance clause, a `@Suite` trait).
        func node(holding located: OccurrenceFacts.Located) -> Node? {
            switch resolver.container(of: located).identity {
            case .record(let key):
                .record(outermost(key))

            case .symbol(let usr):
                .symbol(usr)

            case .file, .type:
                nil
            }
        }

        /// Adds what `occurrence`, a reference, refers to.
        mutating func add(_ occurrence: IndexOccurrenceFact, to references: inout References) {
            let usr = occurrence.usr
            references.types.formUnion(
                occurrence.relations
                    .filter { $0.roles & IndexSymbolKind.RelationRole.receivedBy != 0 }
                    .map(\.usr)
            )
            guard TestCallGraph.typeKinds.contains(occurrence.kind) == false else {
                references.types.insert(usr)
                return
            }
            if let type = type(of: usr) {
                references.types.insert(type)
            }
            for record in records(named: usr, roles: occurrence.roles) {
                if record.role == .production {
                    references.production.insert(record.key)
                } else {
                    references.helpers.insert(.record(outermost(record.key)))
                }
            }
            if facts.definitionTargets[usr, default: []].isDisjoint(with: resolver.input.testModules) == false {
                references.helpers.insert(.symbol(usr))
            }
            guard isSuperCall(occurrence) == false else {
                return
            }
            let mayRun = overriders[usr] ?? overriders(of: usr)
            overriders[usr] = mayRun
            for overrider in mayRun {
                for record in records(named: overrider.usr, roles: occurrence.roles) {
                    let key = record.role == .production ? record.key : outermost(record.key)
                    references.uncertain.insert(Uncertain(node: .record(key), types: overrider.types))
                }
            }
        }
    }
}
