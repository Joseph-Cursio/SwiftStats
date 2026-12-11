//
//  CrossCheckSyntaxReferrer.swift
//  SwiftStatsCore
//
//  A referrer only the syntax side has, as a cross-check item states it
//  (M7b, design §6.6): the referenced type and the syntax type, possibly an
//  extension group, with an edge to it. The JSON names the ends `from` and
//  `to`.
//

/// A referrer of a production type only the syntax side has.
public struct CrossCheckSyntaxReferrer: Codable, Hashable, Sendable {
    /// The JSON keys: `from` and `to` for the two ends.
    private enum CodingKeys: String, CodingKey {
        case source = "from"
        case target = "to"
    }

    /// The referenced type.
    public let target: CrossCheckEndpoint
    /// The syntax type with an edge to it, possibly an extension group.
    public let source: CrossCheckEndpoint
}
