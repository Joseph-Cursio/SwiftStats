//
//  CrossCheckCount.swift
//  SwiftStatsCore
//
//  How many cross-check items one kind has (M7b, design §6.6): the block's
//  `counts` give each kind M7b can produce, zeros included, as `{kind,
//  count}`; its `countsBySide` give each kind, family and side that has
//  items, as `{kind, family, side, count}`, side null for module values,
//  in kind, family, side order. Both are derived from the items, so they
//  are written, never read back.
//

/// The item count of one kind, or of one kind, family and side.
public struct CrossCheckCount: Encodable, Hashable, Sendable {
    /// The JSON keys.
    private enum CodingKeys: String, CodingKey {
        case count
        case family
        case kind
        case side
    }

    /// The kind.
    public let kind: CrossCheckKind
    /// The family; nil in `counts`.
    public let family: CrossCheckFamily?
    /// The side; nil in `counts`, and for module values.
    public let side: CrossCheckSide?
    /// How many items.
    public let count: Int

    /// Whether `lhs` comes before `rhs`: by kind in list order, then
    /// family in family order, then side (`index`, `syntax`, none).
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        let left = [lhs.kind.rank, lhs.family?.rank ?? 0, CrossCheckSide.rank(lhs.side)]
        let right = [rhs.kind.rank, rhs.family?.rank ?? 0, CrossCheckSide.rank(rhs.side)]
        return left.lexicographicallyPrecedes(right)
    }

    /// Writes the count to `encoder`: kind and count, and for a count by
    /// side its family and side, a module value's side as null.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(count, forKey: .count)
        if let family {
            try container.encode(family, forKey: .family)
            try container.encode(side, forKey: .side)
        }
    }
}
