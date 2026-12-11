//
//  CrossCheckReport.swift
//  SwiftStatsCore
//
//  The comparison of the syntax and index coupling values (M7b, design
//  §6.6), the scan JSON's `syntaxCoupling.crossCheck`: why the two sides
//  weren't compared, or the agreements per family, the syntax pairs left
//  out (self pairs and the implicit modules), the items' counts per kind
//  (every kind M7b can produce, in list order, zeros included) and per
//  kind, family and side (non-zero only), and every item (`CrossCheck`).
//  The fan-out kinds M7b can't produce and the values with no index
//  counterpart are always listed. When the sides weren't compared, the
//  lists are empty and `excluded` is null. Every key is written, nulls
//  included. It is kept only in the scan JSON, the stored report blob
//  (design §6.8): every input it reads is stored, so it is recomputed from
//  the rows whenever a report is attached.
//

/// The cross-check of the syntax side against the index side.
public struct CrossCheckReport: Codable, Hashable, Sendable {
    /// The equal pairs, values, edges, referrers or cycles of one family.
    public struct Agreement: Codable, Hashable, Sendable {
        /// The family.
        public let family: CrossCheckFamily
        /// How many agree.
        public let count: Int
    }

    /// The syntax module pairs left out of the comparison.
    public struct Excluded: Codable, Hashable, Sendable {
        /// Pairs whose two ends are one target.
        public let selfPairs: Int
        /// Pairs to `Swift`, `_Concurrency` or `_StringProcessing`.
        public let implicitModulePairs: Int
    }

    /// The JSON keys.
    private enum CodingKeys: String, CodingKey {
        case agreements
        case counts
        case countsBySide
        case excluded
        case items
        case noIndexCounterpart
        case notCompared
        case notProducedInM7b
    }

    /// The values with no index counterpart (design §6.4), in its order.
    static let noIndexCounterpart = [
        "fanOut", "fanOutImplicitMember", "fanOutChained", "byReceiver", "distinctBaseNames", "macroExpansions",
        "defaultedParameters", "variadicParameters", "inoutParameters", "closureParameters",
        "escapingClosureParameters", "globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs",
        "singletonRefs", "nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties",
        "subscripts", "noa", "caseCount", "wmcCognitive", "wmcDecisions", "wmcIsDefaults", "lcom4",
        "lcom4NullReason", "ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs",
        "externalNameCount", "platformNameCount", "unresolvedTypeRefs", "ambiguousTypeRefs",
        "hasKnownAttachedMacro", "ceWithReexports", "caWithReexports", "conditions"
    ]

    /// Why the two sides weren't compared; nil when they were.
    public let notCompared: CrossCheckNotCompared?
    /// The agreements per family, in family order; empty when not
    /// compared.
    public let agreements: [Agreement]
    /// The syntax pairs left out; nil when not compared.
    public let excluded: Excluded?
    /// Every item, in design §6.7's order; empty when not compared.
    public let items: [CrossCheckItem]

    /// The item count of every kind M7b can produce, in list order, zeros
    /// included; empty when not compared.
    public var counts: [CrossCheckCount] {
        guard notCompared == nil else {
            return []
        }
        let tally = Dictionary(grouping: items, by: \.kind).mapValues(\.count)
        return CrossCheckKind.produced.map { CrossCheckCount(kind: $0, family: nil, side: nil, count: tally[$0] ?? 0) }
    }

    /// The item count of each kind, family and side that has one, in kind,
    /// family, side order.
    public var countsBySide: [CrossCheckCount] {
        let tally = Dictionary(grouping: items) { item in
            CrossCheckCount(kind: item.kind, family: item.family, side: item.side, count: 0)
        }
        return tally.map { group, members in
            CrossCheckCount(kind: group.kind, family: group.family, side: group.side, count: members.count)
        }
        .sorted(by: CrossCheckCount.precedes)
    }

    /// Creates the report. Fields are documented on their properties.
    init(notCompared: CrossCheckNotCompared?, agreements: [Agreement], excluded: Excluded?, items: [CrossCheckItem]) {
        self.notCompared = notCompared
        self.agreements = agreements
        self.excluded = excluded
        self.items = items
    }

    /// Reads the block from `decoder`; the counts and the fixed lists are
    /// derived, so they aren't read back.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        notCompared = try container.decodeIfPresent(CrossCheckNotCompared.self, forKey: .notCompared)
        agreements = try container.decode([Agreement].self, forKey: .agreements)
        excluded = try container.decodeIfPresent(Excluded.self, forKey: .excluded)
        items = try container.decode([CrossCheckItem].self, forKey: .items)
    }

    /// The block when the sides weren't compared, for `reason`.
    static func notCompared(_ reason: CrossCheckNotCompared) -> Self {
        Self(notCompared: reason, agreements: [], excluded: nil, items: [])
    }

    /// Writes the block to `encoder`, every key, nulls included.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(notCompared, forKey: .notCompared)
        try container.encode(agreements, forKey: .agreements)
        try container.encode(excluded, forKey: .excluded)
        try container.encode(counts, forKey: .counts)
        try container.encode(countsBySide, forKey: .countsBySide)
        try container.encode(CrossCheckKind.notProducedInM7b.map(\.rawValue), forKey: .notProducedInM7b)
        try container.encode(items, forKey: .items)
        try container.encode(Self.noIndexCounterpart, forKey: .noIndexCounterpart)
    }
}
