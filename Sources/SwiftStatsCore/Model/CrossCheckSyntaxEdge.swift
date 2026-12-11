//
//  CrossCheckSyntaxEdge.swift
//  SwiftStatsCore
//
//  A type edge only the syntax side has, as a cross-check item states it
//  (M7b, design §6.6): its two ends, the edge kinds of the stored edges
//  merged under their keys, the first one's target class, whether every
//  one spells the target only through a typealias, their credited
//  references and the first one with a position. The JSON names the ends
//  `from` and `to`, and writes every field, a missing target class or
//  position as null (§6.6: "null when no reference has a position").
//

/// A type edge only the syntax side has.
public struct CrossCheckSyntaxEdge: Codable, Hashable, Sendable {
    /// The JSON keys: `from` and `to` for the two ends.
    private enum CodingKeys: String, CodingKey {
        case aliasOnly
        case file
        case kinds
        case line
        case references
        case source = "from"
        case target = "to"
        case targetClass
    }

    /// The referring type.
    public let source: CrossCheckEndpoint
    /// The referenced type.
    public let target: CrossCheckEndpoint
    /// The edge kinds of the syntax edges merged, united and sorted.
    public let kinds: [String]
    /// The first merged edge's target class.
    public let targetClass: String?
    /// Whether every merged edge spells the target only through a
    /// typealias.
    public let aliasOnly: Bool
    /// Their credited references, summed.
    public let references: Int
    /// The first credited reference's file; nil when none has one.
    public let file: String?
    /// Its line.
    public let line: Int?

    /// Writes every field, a missing one as null.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(target, forKey: .target)
        try container.encode(kinds, forKey: .kinds)
        try container.encode(targetClass, forKey: .targetClass)
        try container.encode(aliasOnly, forKey: .aliasOnly)
        try container.encode(references, forKey: .references)
        try container.encode(file, forKey: .file)
        try container.encode(line, forKey: .line)
    }
}
