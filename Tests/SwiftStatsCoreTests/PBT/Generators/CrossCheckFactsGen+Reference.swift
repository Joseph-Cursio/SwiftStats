//
//  CrossCheckFactsGen+Reference.swift
//  SwiftStatsCoreTests
//
//  The adapter from the product's cross-check facts to the reference's
//  (M7b, design §9.4 "through an adapter"), the shuffle of every input
//  list, the SCCs the generator's cycles come from (a reachability model,
//  not `TypeCycles`), and the labels the census and the antecedents count.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// Where each list starts reading the shuffle's keys.
    private enum Salt: Int {
        /// Cycles' own order.
        case cycleMembers = 1
        /// The cycles.
        case cycles
        /// Module edges.
        case moduleEdges
        /// Index types.
        case indexTypes
        /// Syntax edges.
        case syntaxEdges
        /// Syntax pairs.
        case syntaxPairs
        /// Syntax types.
        case syntaxTypes
        /// System modules.
        case systemModules
        /// Targets.
        case targets
        /// Type edge rows.
        case typeEdges
        /// Type records.
        case typeRecords
    }

    /// The reference's key of `key`.
    static func referenceKey(_ key: CrossCheckKey) -> CrossCheckReference.Key {
        .init(
            module: key.module,
            typePath: key.typePath,
            typeFile: key.typeFile,
            isGroup: key.isGroup,
            localTo: key.localTo
        )
    }

    /// The reference's identity of `identity`, one of `facts`'.
    static func referenceIdentity(
        _ identity: SyntaxTypeIdentity,
        in facts: CrossCheckFacts
    ) -> CrossCheckReference.Identity {
        CrossCheckReference.Identity(key: referenceKey(facts.key(of: identity)), localTo: identity.localTo)
    }

    /// `facts` as the reference reads them.
    static func reference(_ facts: CrossCheckFacts) -> CrossCheckReference.Facts {
        var read = CrossCheckReference.Facts()
        readSyntax(facts, into: &read)
        readIndex(facts, into: &read)
        return read
    }

    /// `facts`' syntax side, and its targets, as the reference reads them.
    private static func readSyntax(_ facts: CrossCheckFacts, into read: inout CrossCheckReference.Facts) {
        read.targets = facts.targets.map { .init(name: $0.name, isTest: $0.isTest, isPlugin: $0.isPlugin) }
        read.syntaxTypes = facts.syntaxTypes.map { type in
            .init(
                identity: referenceIdentity(type.identity, in: facts),
                isTest: type.isTest,
                file: type.file,
                line: type.line
            )
        }
        read.syntaxEdges = facts.syntaxEdges.map { edge in
            .init(
                source: referenceIdentity(edge.source, in: facts),
                target: referenceIdentity(edge.target, in: facts),
                kinds: edge.kinds,
                targetClass: edge.targetClass,
                aliasOnly: edge.aliasOnly,
                references: edge.references,
                conditionalReferences: edge.conditionalReferences,
                file: edge.file,
                line: edge.line
            )
        }
        read.syntaxCycles = facts.syntaxCycles.map { $0.map { referenceIdentity($0, in: facts) } }
        read.syntaxPairs = facts.syntaxPairs.map { pair in
            .init(
                sourceModule: pair.fromModule,
                targetModule: pair.toModule,
                facts: pair.facts,
                conditionalFacts: pair.conditionalFacts,
                exportedFacts: pair.exportedFacts,
                conditions: pair.conditions,
                files: pair.files
            )
        }
        read.syntaxValues = facts.moduleValues.mapValues { values in
            .init(
                ceAll: values.ceAll,
                cePackage: values.cePackage,
                caDirect: values.caDirect,
                caTests: values.caTests,
                instability: values.instability
            )
        }
    }

    /// `facts`' index side, and its records and function types, as the
    /// reference reads them.
    private static func readIndex(_ facts: CrossCheckFacts, into read: inout CrossCheckReference.Facts) {
        read.indexTypes = facts.indexTypes.map { type in
            .init(key: referenceKey(facts.key(of: type)), usr: type.usr, cycle: type.cycle)
        }
        read.typeEdges = facts.typeEdges.map { row in
            .init(
                target: referenceKey(row.target),
                source: row.source.map(referenceKey),
                container: row.container,
                mask: Int(row.mask.rawValue),
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
        read.systemModules = facts.systemModules.map { .init(module: $0.module, systemModule: $0.systemModule) }
        read.moduleEdges = facts.moduleEdges.map { edge in
            .init(
                sourceModule: edge.fromModule,
                targetModule: edge.toModule,
                isPackage: edge.kind == .package,
                references: edge.references,
                files: edge.files
            )
        }
        read.typeRecords = facts.typeRecords.map { record in
            .init(
                module: record.module,
                name: record.name,
                file: record.file,
                isExtension: record.isExtension,
                isLocal: record.isLocal,
                start: .init(line: record.range.start.line, column: record.range.start.column),
                end: .init(line: record.range.end.line, column: record.range.end.column),
                hasIfConfig: record.hasIfConfig
            )
        }
        read.functionTypes = facts.functionTypes.mapValues { function in
            .init(
                module: function.module,
                typePath: function.typePath,
                typeFile: function.typeFile ?? "",
                parentKey: function.parentKey
            )
        }
    }

    /// The shuffle's keys from `seed`: SplitMix64's outputs
    /// (`CompressionContent`'s constants), one per list position.
    static func keys(seed: Int) -> [Int] {
        var state = UInt64(bitPattern: Int64(seed))
        return (0..<shuffleKeys).map { _ in
            state &+= CompressionContent.golden
            var mixed = state
            mixed = (mixed ^ (mixed >> CompressionContent.firstShift)) &* CompressionContent.firstMultiplier
            mixed = (mixed ^ (mixed >> CompressionContent.secondShift)) &* CompressionContent.secondMultiplier
            return Int(truncatingIfNeeded: mixed ^ (mixed >> CompressionContent.thirdShift))
        }
    }

    /// `list` in the order of `keys`, read from `salt` on, ties in list
    /// order.
    static func shuffled<Element>(_ list: [Element], keys: [Int], salt: Int) -> [Element] {
        list.indices
            .sorted { lhs, rhs in
                let left = keys[(lhs + salt) % keys.count]
                let right = keys[(rhs + salt) % keys.count]
                return left == right ? lhs < rhs : left < right
            }
            .map { list[$0] }
    }

    /// `facts` with every list, and each cycle's members, in another order.
    static func shuffled(_ facts: CrossCheckFacts, keys: [Int]) -> CrossCheckFacts {
        var moved = facts
        let members = facts.syntaxCycles.map { shuffled($0, keys: keys, salt: Salt.cycleMembers.rawValue) }
        moved.targets = shuffled(facts.targets, keys: keys, salt: Salt.targets.rawValue)
        moved.syntaxTypes = shuffled(facts.syntaxTypes, keys: keys, salt: Salt.syntaxTypes.rawValue)
        moved.syntaxEdges = shuffled(facts.syntaxEdges, keys: keys, salt: Salt.syntaxEdges.rawValue)
        moved.syntaxCycles = shuffled(members, keys: keys, salt: Salt.cycles.rawValue)
        moved.syntaxPairs = shuffled(facts.syntaxPairs, keys: keys, salt: Salt.syntaxPairs.rawValue)
        moved.indexTypes = shuffled(facts.indexTypes, keys: keys, salt: Salt.indexTypes.rawValue)
        moved.typeEdges = shuffled(facts.typeEdges, keys: keys, salt: Salt.typeEdges.rawValue)
        moved.systemModules = shuffled(facts.systemModules, keys: keys, salt: Salt.systemModules.rawValue)
        moved.moduleEdges = shuffled(facts.moduleEdges, keys: keys, salt: Salt.moduleEdges.rawValue)
        moved.typeRecords = shuffled(facts.typeRecords, keys: keys, salt: Salt.typeRecords.rawValue)
        return moved
    }

    /// The strongly connected components of two or more `nodes` under
    /// `edges`, by a reachability closure: two nodes share one when each
    /// reaches the other. A member of one has an edge in and an edge out,
    /// so only such nodes are closed over, in the order of `nodes`: a seed
    /// draws the same components in every process, whatever `Set`'s order.
    static func components<Node: Hashable>(nodes: [Node], edges: [(Node, Node)]) -> [[Node]] {
        let sources = Set(edges.map(\.0))
        let targets = Set(edges.map(\.1))
        var seen: Set<Node> = []
        let distinct = nodes.filter { sources.contains($0) && targets.contains($0) && seen.insert($0).inserted }
        let place = Dictionary(uniqueKeysWithValues: distinct.enumerated().map { ($1, $0) })
        var reaches = Array(repeating: Array(repeating: false, count: distinct.count), count: distinct.count)
        for (source, target) in edges {
            if let from = place[source], let into = place[target] {
                reaches[from][into] = true
            }
        }
        for middle in distinct.indices {
            for from in distinct.indices where reaches[from][middle] {
                for into in distinct.indices where reaches[middle][into] {
                    reaches[from][into] = true
                }
            }
        }
        var found: [[Node]] = []
        var placed: Set<Int> = []
        for from in distinct.indices where placed.contains(from) == false {
            let members = distinct.indices.filter { $0 == from || (reaches[from][$0] && reaches[$0][from]) }
            placed.formUnion(members)
            if members.count > 1 {
                found.append(members.map { distinct[$0] })
            }
        }
        return found
    }

    /// What `drawn` reaches: each family with an item, each kind the
    /// reference gives an item, each reference class among its rows, and
    /// whether it holds a shared key, a conditional pair or a system
    /// module.
    static func labels(of drawn: Drawn) -> Set<String> {
        labels(of: drawn, items: CrossCheckReference.items(of: drawn.reference))
    }

    /// What `drawn` reaches, given the reference's `items` on it.
    static func labels(of drawn: Drawn, items: [CrossCheckReference.Item]) -> Set<String> {
        var labels = Set(items.map { "a \($0.family.rawValue) item" })
        labels.formUnion(items.map { "a \($0.kind.rawValue) item" })
        labels.formUnion(drawn.rowClasses.map { "a \($0.rawValue) row" })
        let syntaxKeys = Dictionary(grouping: drawn.facts.syntaxTypes) { CrossCheckKey($0.identity) }.values
        let indexKeys = Dictionary(grouping: drawn.facts.indexTypes, by: CrossCheckKey.init).values
        if syntaxKeys.contains(where: { $0.count > 1 }) || indexKeys.contains(where: { $0.count > 1 }) {
            labels.insert("a shared key")
        }
        if drawn.facts.syntaxPairs.contains(where: { $0.conditionalFacts > 0 }) {
            labels.insert("a conditional pair")
        }
        if drawn.facts.systemModules.isEmpty == false {
            labels.insert("a system module")
        }
        labels.formUnion(reviewLabels(of: drawn.facts))
        labels.formUnion(localLabels(of: drawn, items: items))
        labels.formUnion(attributeLabels(of: drawn.reference, items: items))
        labels.formUnion(positionLabels(of: drawn.facts, items: items))
        labels.formUnion(conditionalLabels(of: drawn.facts, items: items))
        labels.formUnion(maskLabels(of: drawn.reference, items: items))
        labels.formUnion(nameLabels(of: drawn.reference, items: items))
        labels.formUnion(spellingLabels(of: drawn.reference, items: items))
        labels.formUnion(crowdingLabels(of: drawn, items: items))
        labels.formUnion(cycleLabels(of: drawn, items: items))
        labels.formUnion(ownerLabels(of: drawn, items: items))
        labels.formUnion(valueLabels(of: drawn, items: items))
        labels.formUnion(testLabels(of: drawn.reference, items: items))
        labels.formUnion(excludedLabels(of: drawn.reference))
        labels.formUnion(shapeLabels(of: drawn.reference, items: items))
        return labels
    }

    /// The cases step 7's review added (design erratum E8, review finding
    /// 2): an index edge whose rows' masks OR to `implicit` beside a plain
    /// type mention (rule 27 is then not the only class); a file-scoped
    /// type; a syntax edge into a type an enclosing type's `typealias`
    /// edge reaches; and an import of a module the toolchain implies.
    static func reviewLabels(of facts: CrossCheckFacts) -> Set<String> {
        var labels: Set<String> = []
        var masks: [CrossCheck.EdgeKey: TypeEdgeMask] = [:]
        for row in facts.typeEdges where row.mask.contains(.edge) {
            if let source = row.source {
                masks[CrossCheck.EdgeKey(source: source, target: row.target), default: []].formUnion(row.mask)
            }
        }
        if masks.values.contains(where: { $0.isSuperset(of: [.implicit, .typeMention, .sitePlain]) }) {
            labels.insert("an implicit edge with a plain mention")
        }
        if facts.syntaxTypes.contains(where: { $0.identity.typeFile.isEmpty == false }) {
            labels.insert("a file-scoped type")
        }
        let aliased = facts.syntaxEdges.filter { $0.kinds.contains("typealias") }
        let enclosed = facts.syntaxEdges.contains { edge in
            aliased.contains { alias in
                alias.target == edge.target
                    && CrossCheck.encloses(.init(CrossCheckKey(alias.source)), .init(CrossCheckKey(edge.source)))
            }
        }
        if enclosed {
            labels.insert("an enclosing alias")
        }
        if facts.syntaxPairs.contains(where: { CrossCheck.toolchainModules.contains($0.toModule) }) {
            labels.insert("a toolchain import")
        }
        return labels
    }
}
