//
//  CrossCheckFactsGen+ShapeLabels.swift
//  SwiftStatsCoreTests
//
//  The labels that properties of the whole block need and no drawn shape
//  owns (M7b, design §6.2, §6.6, §6.7), and for each such property the list
//  of every label it must reach, those of the other files among them: the
//  items' order, their fields, the sets they come from and the summaries
//  beside them. No draw is made for these labels alone, so each reads what
//  it names from the facts or from the reference's items:
//  - **Order:** two items of one family, kind and side, whose keys alone
//    order them; two of them whose keys' first parts are equal; and an item
//    of every family.
//  - **Fields:** an item naming a type whose key several types or USRs
//    hold, and one naming a type whose key one local type alone holds.
//  - **Sets:** an edge of a test target beside one of none, and an
//    index-only referrer that is a container.
//  - **Summaries:** a module pair, an edge and a referrer both sides hold.
//    No item shows an agreement. A cycle both sides hold has its label in
//    `CrossCheckFactsGen+CycleLabels`, and some module value agrees in
//    nearly every draw.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The label of two items that only their keys order.
    static let twoOfAGroup = "two items of one family, kind and side"
    /// The label of two such items whose keys begin with one part.
    static let pastFirstPart = "a key decided past its first part"
    /// The label of a draw with an item of each family.
    static let everyFamily = "items of every family"
    /// The label of an item's endpoint held by several syntax types or USRs.
    static let sharedEndpoint = "a `sharedBy` endpoint"
    /// The label of an item's endpoint held by one syntax type, a local one.
    static let localEndpoint = "a `localTo` endpoint"
    /// The label of a syntax edge with a test type at an end beside one
    /// between production types.
    static let testSplit = "a test-scope split"
    /// The label of an index-only referrer that no type owns.
    static let containerRow = "a container row"
    /// The label of a compared module pair both sides hold.
    static let agreedPair = "an agreed module pair"
    /// The label of a type edge both sides hold.
    static let agreedEdge = "an agreed edge"
    /// The label of a referrer both sides hold.
    static let agreedReferrer = "an agreed referrer"

    /// How many parts spell a type in an item's key.
    private static let keyWidth = referenceKey(CrossCheckKey(pool[0])).parts.count

    /// What a property of the items' order must reach.
    static let itemOrderLabels = [twoOfAGroup, pastFirstPart, orderedByNFC, everyFamily, tiedCycles, overlapChain]
    /// What a property of the items' fields must reach.
    static let itemFieldLabels = [edgeRowLabels, referrerRowLabels].flatMap { [$0.files, $0.line, $0.unplaced] }
        + [twoPositions, laterLineFirst, laterFileFirst, mixedAliases, twoMasks]
        + [sharedEndpoint, localEndpoint, ownTestEdge, overlapChain, unscannedEdge] + spellingLabels
    /// What the set model must reach beside an item of each family.
    static let itemSetLabels = [sharedMerge, testSplit, containerRow, matchedInGroup, excludedPair]
        + spellingLabels + valueLabels
    /// What a property of the summaries must reach.
    static let summaryLabels = [sharedMerge, excludedPair, selfPair]
        + CrossCheckReferenceRun.implicitModules.sorted().map(implicitPair)
        + [agreedPair, agreedEdge, agreedReferrer, agreedMerge, matchedInGroup, unscannedEdge]

    /// Whether one of `items`, the reference's, is a referrer that no type
    /// owns: its key has the referenced type's parts and one text more.
    static func hasContainerReferrer(_ items: [CrossCheckReference.Item]) -> Bool {
        items.contains { $0.family == .referrers && $0.key.count == keyWidth + 1 }
    }

    /// The shape labels `facts` reach, given the reference's `items`.
    static func shapeLabels(of facts: CrossCheckReference.Facts, items: [CrossCheckReference.Item]) -> Set<String> {
        orderLabels(of: items)
            .union(endpointLabels(of: facts, items: items))
            .union(setLabels(of: facts, items: items))
    }

    /// The labels of the order of `items`, the reference's, in its order: by
    /// family, kind and side, then by key.
    private static func orderLabels(of items: [CrossCheckReference.Item]) -> Set<String> {
        let groups = zip(items, items.dropFirst()).filter { first, second in
            first.family == second.family && first.kind == second.kind && first.side == second.side
        }
        var labels: Set<String> = groups.isEmpty ? [] : [twoOfAGroup]
        if groups.contains(where: { $0.0.key.first == $0.1.key.first }) {
            labels.insert(pastFirstPart)
        }
        if Set(items.map(\.family)).count == CrossCheckReference.Family.allCases.count {
            labels.insert(everyFamily)
        }
        return labels
    }

    /// The labels of the types `items` name, by who holds their keys in
    /// `facts`.
    private static func endpointLabels(
        of facts: CrossCheckReference.Facts,
        items: [CrossCheckReference.Item]
    ) -> Set<String> {
        let holders = Dictionary(grouping: facts.syntaxTypes, by: \.identity.key)
        let usrs = Dictionary(grouping: facts.indexTypes, by: \.key).mapValues { Set($0.map { Array($0.usr.utf8) }) }
        let shared = Set(holders.filter { $0.value.count > 1 }.map(\.key.parts))
            .union(usrs.filter { $0.value.count > 1 }.map(\.key.parts))
        let alone = holders.values.filter { $0.count == 1 }.joined()
        let local = Set(alone.filter { $0.identity.localTo.isEmpty == false }.map(\.identity.key.parts))
        let named = Set(items.flatMap(endpoints))
        return Set([
            named.isDisjoint(with: shared) ? nil : sharedEndpoint,
            named.isDisjoint(with: local) ? nil : localEndpoint
        ].compactMap(\.self))
    }

    /// The parts of each type `item` names: an edge's ends, the referenced
    /// type and its owner if any, or a cycle's members.
    static func endpoints(of item: CrossCheckReference.Item) -> [[String]] {
        guard [.edges, .referrers, .cycles].contains(item.family) else {
            return []
        }
        return stride(from: 0, through: item.key.count - keyWidth, by: keyWidth).map { start in
            Array(item.key[start..<(start + keyWidth)])
        }
    }

    /// The labels of the members of the two sides' sets, on `facts`.
    private static func setLabels(
        of facts: CrossCheckReference.Facts,
        items: [CrossCheckReference.Item]
    ) -> Set<String> {
        typealias EdgeKey = CrossCheckReferenceRun.EdgeKey
        typealias Mask = CrossCheckReference.Mask
        let tests = Set(facts.targets.filter(\.isTest).map(\.name))
        let edges = facts.syntaxEdges.map { EdgeKey(source: $0.source.key, target: $0.target.key) }
        let production = Set(edges.filter { tests.isDisjoint(with: [$0.source.module, $0.target.module]) })
        let agreed = facts.typeEdges.filter { row in
            row.source.map { production.contains(EdgeKey(source: $0, target: row.target)) } ?? false
        }
        let imports = Set(facts.moduleEdges.map { [$0.sourceModule, $0.targetModule] })
        let reached = [
            testSplit: production.isEmpty == false && edges.contains { production.contains($0) == false },
            containerRow: hasContainerReferrer(items),
            agreedPair: facts.syntaxPairs.contains { pair in
                pair.sourceModule != pair.targetModule
                    && CrossCheckReferenceRun.implicitModules.contains(pair.targetModule) == false
                    && imports.contains([pair.sourceModule, pair.targetModule])
            },
            agreedEdge: agreed.contains { $0.mask & Mask.edge != 0 },
            agreedReferrer: agreed.contains { $0.mask & Mask.sameTarget != 0 }
        ]
        return Set(reached.filter(\.value).keys)
    }
}
