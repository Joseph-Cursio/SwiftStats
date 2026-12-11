//
//  CouplingRollup.swift
//  SwiftStatsCore
//
//  A roll-up's SwiftCodeMetrics coupling figures (M7b, design §8.3), in
//  three groups. The module group is the target's module values, on
//  module-scope roll-ups only. The function group summarises the scope's
//  records, the population the complexity distributions use: fan-out and
//  its two side counts over the records SwiftCodeMetrics computed, and how
//  many records reach mutable globals, mutable statics or singletons. The
//  type group summarises the scope's production nominal types (extension
//  groups and test types left out): weighted methods, `ce` and
//  `caWithinModule` as distributions, LCOM4 above 1 and each null reason,
//  and the edges, cycles and unresolved extensions among them. The
//  function and type groups are present exactly when the scan holds
//  syntax coupling (an M7b scan), on every roll-up, test scopes included,
//  where the type group counts no type. They flatten into `coupling.*`
//  roll-up metrics of the `swiftstats` collector (`coupling.fanOut.median`,
//  `coupling.lcom4Null.no_state_use`), so they diff and trend without new
//  code.
//

/// The coupling figures of one roll-up.
public struct CouplingRollup: Codable, Hashable, Sendable {
    /// How many types of the population have LCOM4 null for one reason.
    public struct ReasonCount: Codable, Hashable, Sendable {
        /// The reason.
        public let reason: SyntaxTypeValues.NullReason
        /// How many types give it.
        public let count: Int
    }

    /// The JSON keys: the property names, but `ce` for `ceTotals`.
    private enum CodingKeys: String, CodingKey {
        case caWithinModule
        case ceTotals = "ce"
        case fanOut
        case fanOutChained
        case fanOutImplicitMember
        case lcom4AboveOne
        case lcom4Null
        case module
        case mutableGlobalUsers
        case mutableStaticUsers
        case singletonUsers
        case typeCycles
        case typeEdges
        case typesInCycles
        case unresolvedExtensions
        case wmc
    }

    /// The null reasons in the order they are listed (design §2.3).
    static let reasonOrder: [SyntaxTypeValues.NullReason] = [
        .notApplicableKind, .noStoredProperties, .fewerThanTwoMembers, .noStateUse
    ]

    /// The module's values; nil at project scope.
    public let module: SyntaxModuleValues?
    /// Headline fan-out of the records SwiftCodeMetrics computed; nil
    /// without syntax coupling.
    public let fanOut: Distribution?
    /// Implicit-member fan-out of those records.
    public let fanOutImplicitMember: Distribution?
    /// Chained fan-out of those records.
    public let fanOutChained: Distribution?
    /// Records that reach at least one mutable global.
    public let mutableGlobalUsers: Int?
    /// Records that reach at least one mutable static.
    public let mutableStaticUsers: Int?
    /// Records that reach at least one singleton.
    public let singletonUsers: Int?
    /// Weighted methods per class, by cognitive complexity, of the
    /// production nominal types; nil without syntax coupling.
    public let wmc: Distribution?
    /// Their `ceTotal` (JSON `ce`).
    public let ceTotals: Distribution?
    /// Their `caWithinModule`.
    public let caWithinModule: Distribution?
    /// Those with LCOM4 above 1.
    public let lcom4AboveOne: Int?
    /// Those with LCOM4 null, by reason, every reason listed in
    /// `reasonOrder`, zeros included; empty, and left out of the JSON,
    /// without syntax coupling.
    public let lcom4Null: [ReasonCount]
    /// Syntax type edges whose two ends are among them.
    public let typeEdges: Int?
    /// Syntax cycles one of them is in.
    public let typeCycles: Int?
    /// Those in a syntax cycle.
    public let typesInCycles: Int?
    /// Unresolved extensions in the scope's targets, when they are
    /// production targets; 0 on a test scope.
    public let unresolvedExtensions: Int?

    /// The module group alone: `module`'s values, no function or type group.
    public init(module: SyntaxModuleValues?) {
        self.init(module: module, records: [], syntax: nil, isProduction: false)
    }

    /// The three groups: `module` (nil at project scope), and the function
    /// and type groups of `records` and `syntax`, the scope's own, nil
    /// when the scan holds no syntax coupling. `isProduction` says the
    /// scope's targets are production targets, whose unresolved
    /// extensions count.
    init(module: SyntaxModuleValues?, records: [FunctionRecord], syntax: SyntaxCouplingReport?, isProduction: Bool) {
        self.module = module
        let computed = syntax.map { _ in
            records.filter { $0.coupling?.status == .computed }.compactMap(\.coupling?.fanOut)
        }
        fanOut = computed.map { Distribution($0.map(\.headline)) }
        fanOutImplicitMember = computed.map { Distribution($0.map(\.implicitMember)) }
        fanOutChained = computed.map { Distribution($0.map(\.chained)) }
        let common = syntax.map { _ in records.compactMap(\.coupling?.common) }
        mutableGlobalUsers = common?.count { $0.mutableGlobalRefs > 0 }
        mutableStaticUsers = common?.count { $0.mutableStaticRefs > 0 }
        singletonUsers = common?.count { $0.singletonRefs > 0 }
        let population = syntax.map(Self.population)
        wmc = population.map { Distribution($0.map(\.wmcCognitive)) }
        ceTotals = population.map { Distribution($0.map(\.ceTotal)) }
        caWithinModule = population.map { Distribution($0.map(\.caWithinModule)) }
        lcom4AboveOne = population?.count { ($0.lcom4 ?? 0) > 1 }
        lcom4Null = population.map(Self.nullReasons) ?? []
        let members = Set((population ?? []).map(\.identity))
        typeEdges = syntax?.typeEdges.count { members.contains($0.source) && members.contains($0.target) }
        typeCycles = population.map { Set($0.compactMap(\.cycle)).count }
        typesInCycles = population?.count { $0.cycle != nil }
        unresolvedExtensions = syntax.map { isProduction ? $0.unresolvedExtensions.count : 0 }
    }

    /// Decodes the figures, an absent `lcom4Null` read as empty.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        module = try container.decodeIfPresent(SyntaxModuleValues.self, forKey: .module)
        fanOut = try container.decodeIfPresent(Distribution.self, forKey: .fanOut)
        fanOutImplicitMember = try container.decodeIfPresent(Distribution.self, forKey: .fanOutImplicitMember)
        fanOutChained = try container.decodeIfPresent(Distribution.self, forKey: .fanOutChained)
        mutableGlobalUsers = try container.decodeIfPresent(Int.self, forKey: .mutableGlobalUsers)
        mutableStaticUsers = try container.decodeIfPresent(Int.self, forKey: .mutableStaticUsers)
        singletonUsers = try container.decodeIfPresent(Int.self, forKey: .singletonUsers)
        wmc = try container.decodeIfPresent(Distribution.self, forKey: .wmc)
        ceTotals = try container.decodeIfPresent(Distribution.self, forKey: .ceTotals)
        caWithinModule = try container.decodeIfPresent(Distribution.self, forKey: .caWithinModule)
        lcom4AboveOne = try container.decodeIfPresent(Int.self, forKey: .lcom4AboveOne)
        lcom4Null = try container.decodeIfPresent([ReasonCount].self, forKey: .lcom4Null) ?? []
        typeEdges = try container.decodeIfPresent(Int.self, forKey: .typeEdges)
        typeCycles = try container.decodeIfPresent(Int.self, forKey: .typeCycles)
        typesInCycles = try container.decodeIfPresent(Int.self, forKey: .typesInCycles)
        unresolvedExtensions = try container.decodeIfPresent(Int.self, forKey: .unresolvedExtensions)
    }

    /// The coupling of a roll-up over `records` and `syntax`, the scope's
    /// own, and `module`'s values: nil when it has neither module values
    /// nor syntax coupling to summarise (a scan from before M7b).
    static func of(
        module: SyntaxModuleValues?,
        records: [FunctionRecord],
        syntax: SyntaxCouplingReport?,
        isProduction: Bool
    ) -> Self? {
        guard module != nil || syntax != nil else {
            return nil
        }
        return Self(module: module, records: records, syntax: syntax, isProduction: isProduction)
    }

    /// The production nominal types of `syntax`: the type group's
    /// population.
    private static func population(_ syntax: SyntaxCouplingReport) -> [SyntaxTypeValues] {
        syntax.types.filter { $0.kindClass == .nominal && $0.isTest == false }
    }

    /// How many of `types` have LCOM4 null for each reason, in
    /// `reasonOrder`.
    private static func nullReasons(_ types: [SyntaxTypeValues]) -> [ReasonCount] {
        reasonOrder.map { reason in
            ReasonCount(reason: reason, count: types.count { $0.lcom4 == nil && $0.lcom4NullReason == reason })
        }
    }

    /// Encodes the figures, nulls and an empty `lcom4Null` left out.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(module, forKey: .module)
        try container.encodeIfPresent(fanOut, forKey: .fanOut)
        try container.encodeIfPresent(fanOutImplicitMember, forKey: .fanOutImplicitMember)
        try container.encodeIfPresent(fanOutChained, forKey: .fanOutChained)
        try container.encodeIfPresent(mutableGlobalUsers, forKey: .mutableGlobalUsers)
        try container.encodeIfPresent(mutableStaticUsers, forKey: .mutableStaticUsers)
        try container.encodeIfPresent(singletonUsers, forKey: .singletonUsers)
        try container.encodeIfPresent(wmc, forKey: .wmc)
        try container.encodeIfPresent(ceTotals, forKey: .ceTotals)
        try container.encodeIfPresent(caWithinModule, forKey: .caWithinModule)
        try container.encodeIfPresent(lcom4AboveOne, forKey: .lcom4AboveOne)
        try container.encodeIfPresent(lcom4Null.isEmpty ? nil : lcom4Null, forKey: .lcom4Null)
        try container.encodeIfPresent(typeEdges, forKey: .typeEdges)
        try container.encodeIfPresent(typeCycles, forKey: .typeCycles)
        try container.encodeIfPresent(typesInCycles, forKey: .typesInCycles)
        try container.encodeIfPresent(unresolvedExtensions, forKey: .unresolvedExtensions)
    }
}
