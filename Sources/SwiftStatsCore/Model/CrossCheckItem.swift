//
//  CrossCheckItem.swift
//  SwiftStatsCore
//
//  One difference between the syntax side and the index side (M7b, design
//  §6.2, §6.6): its kind, and what differs, by family and side, with the
//  fields design §6.6's table gives each. The JSON writes `family`, `kind`
//  and `side` (null for a module value) beside the detail's own fields, in
//  one object.
//

/// One cross-check difference and its kind.
public struct CrossCheckItem: Codable, Hashable, Sendable {
    /// What differs, by family and side.
    public enum Detail: Hashable, Sendable {
        /// A module pair only the index has.
        case indexPair(IndexPair)
        /// A module pair only the syntax side has.
        case syntaxPair(SyntaxPair)
        /// A module value the two sides disagree on.
        case moduleValue(ModuleValue)
        /// A type edge only the index has.
        case indexEdge(CrossCheckIndexEdge)
        /// A type edge only the syntax side has.
        case syntaxEdge(CrossCheckSyntaxEdge)
        /// A referrer only the index has.
        case indexReferrer(CrossCheckIndexReferrer)
        /// A referrer only the syntax side has.
        case syntaxReferrer(CrossCheckSyntaxReferrer)
        /// A cycle with no equal one on the other side.
        case cycle(Cycle, side: CrossCheckSide)
        /// A test target with syntax edges.
        case testModule(TestModule)
    }

    /// The keys every item writes.
    private enum CodingKeys: String, CodingKey {
        case family
        case kind
        case side
    }

    /// Its kind.
    public let kind: CrossCheckKind
    /// What differs.
    public let detail: Detail

    /// Its family.
    public var family: CrossCheckFamily {
        switch detail {
        case .indexPair, .syntaxPair:
            .modulePairs
        case .moduleValue:
            .moduleValues
        case .indexEdge, .syntaxEdge:
            .edges
        case .indexReferrer, .syntaxReferrer:
            .referrers
        case .cycle:
            .cycles
        case .testModule:
            .testModules
        }
    }

    /// The side holding it; nil for a module value.
    public var side: CrossCheckSide? {
        switch detail {
        case .indexPair, .indexEdge, .indexReferrer:
            .index
        case .syntaxPair, .syntaxEdge, .syntaxReferrer, .testModule:
            .syntax
        case .moduleValue:
            nil
        case let .cycle(_, side):
            side
        }
    }

    /// Creates the item. Fields are documented on their properties.
    init(kind: CrossCheckKind, detail: Detail) {
        self.kind = kind
        self.detail = detail
    }

    /// Reads the item from `decoder`: its family and side say which
    /// detail its other fields are.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let familyName = try container.decode(String.self, forKey: .family)
        let kindName = try container.decode(String.self, forKey: .kind)
        guard let named = CrossCheckFamily(rawValue: familyName), let read = CrossCheckKind(rawValue: kindName) else {
            throw DecodingError.dataCorruptedError(
                forKey: .family,
                in: container,
                debugDescription: "no cross-check family \(familyName) or kind \(kindName)"
            )
        }
        let held = try container.decodeIfPresent(CrossCheckSide.self, forKey: .side)
        kind = read
        detail = try Self.detail(family: named, side: held, from: decoder, container: container)
    }

    /// The detail of `family` on `side`, read from `decoder`.
    private static func detail(
        family: CrossCheckFamily,
        side: CrossCheckSide?,
        from decoder: any Decoder,
        container: KeyedDecodingContainer<CodingKeys>
    ) throws -> Detail {
        switch (family, side) {
        case (.modulePairs, .index):
            return .indexPair(try IndexPair(from: decoder))
        case (.modulePairs, .syntax):
            return .syntaxPair(try SyntaxPair(from: decoder))
        case (.moduleValues, nil):
            return .moduleValue(try ModuleValue(from: decoder))
        case (.edges, .index):
            return .indexEdge(try CrossCheckIndexEdge(from: decoder))
        case (.edges, .syntax):
            return .syntaxEdge(try CrossCheckSyntaxEdge(from: decoder))
        case (.referrers, .index):
            return .indexReferrer(try CrossCheckIndexReferrer(from: decoder))
        case (.referrers, .syntax):
            return .syntaxReferrer(try CrossCheckSyntaxReferrer(from: decoder))
        case let (.cycles, side?):
            return .cycle(try Cycle(from: decoder), side: side)
        case (.testModules, .syntax):
            return .testModule(try TestModule(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .side,
                in: container,
                debugDescription: "no cross-check item of family \(family.rawValue) on side \(side?.rawValue ?? "null")"
            )
        }
    }

    /// Writes the item to `encoder`: family, kind and side, then the
    /// detail's own fields.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(family.rawValue, forKey: .family)
        try container.encode(kind.rawValue, forKey: .kind)
        if let side {
            try container.encode(side, forKey: .side)
        } else {
            try container.encodeNil(forKey: .side)
        }
        switch detail {
        case .indexPair(let pair):
            try pair.encode(to: encoder)
        case .syntaxPair(let pair):
            try pair.encode(to: encoder)
        case .moduleValue(let value):
            try value.encode(to: encoder)
        case .indexEdge(let edge):
            try edge.encode(to: encoder)
        case .syntaxEdge(let edge):
            try edge.encode(to: encoder)
        case .indexReferrer(let referrer):
            try referrer.encode(to: encoder)
        case .syntaxReferrer(let referrer):
            try referrer.encode(to: encoder)
        case .cycle(let cycle, _):
            try cycle.encode(to: encoder)
        case .testModule(let module):
            try module.encode(to: encoder)
        }
    }
}
