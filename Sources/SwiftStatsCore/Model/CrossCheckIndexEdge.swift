//
//  CrossCheckIndexEdge.swift
//  SwiftStatsCore
//
//  A type edge only the index has, as a cross-check item states it (M7b,
//  design §6.6): its two ends, the `typeEdge` rows merged under their keys,
//  the OR of their masks as bit names, and the first reference. The JSON
//  names the ends `from` and `to`, and writes every field, a missing
//  position as null.
//

/// A type edge only the index has.
public struct CrossCheckIndexEdge: Codable, Hashable, Sendable {
    /// The JSON keys: `from` and `to` for the two ends.
    private enum CodingKeys: String, CodingKey {
        case column
        case file
        case line
        case mask
        case rows
        case source = "from"
        case target = "to"
    }

    /// The referring type.
    public let source: CrossCheckEndpoint
    /// The referenced type.
    public let target: CrossCheckEndpoint
    /// The `typeEdge` rows merged under the two keys.
    public let rows: Int
    /// The OR of their masks, as bit names in bit order.
    public let mask: [String]
    /// The first reference's file; nil when none has one.
    public let file: String?
    /// Its line.
    public let line: Int?
    /// Its column.
    public let column: Int?

    /// Writes every field, a missing position as null.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(target, forKey: .target)
        try container.encode(rows, forKey: .rows)
        try container.encode(mask, forKey: .mask)
        try container.encode(file, forKey: .file)
        try container.encode(line, forKey: .line)
        try container.encode(column, forKey: .column)
    }
}
