//
//  CrossCheckIndexReferrer.swift
//  SwiftStatsCore
//
//  A referrer only the index has, as a cross-check item states it (M7b,
//  design §6.6): the referenced type, the owning type or the container
//  referring to it, the OR of its rows' masks as bit names, and the first
//  reference. The JSON names the ends `from` and `to`, writes `from` or
//  `fromContainer`, whichever it has, and every other field, a missing
//  position as null.
//

/// A referrer of a production type only the index has.
public struct CrossCheckIndexReferrer: Codable, Hashable, Sendable {
    /// The JSON keys: `from` and `to` for the two ends.
    private enum CodingKeys: String, CodingKey {
        case column
        case file
        case fromContainer
        case line
        case mask
        case source = "from"
        case target = "to"
    }

    /// The referenced type.
    public let target: CrossCheckEndpoint
    /// The owning type referring to it; nil for a container.
    public let source: CrossCheckEndpoint?
    /// The referring container's description, in the first of its rows'
    /// spellings in code point order; nil for an owning type.
    public let fromContainer: String?
    /// The OR of its rows' masks, as bit names in bit order.
    public let mask: [String]
    /// The first reference's file.
    public let file: String?
    /// Its line.
    public let line: Int?
    /// Its column.
    public let column: Int?

    /// Writes `from` or `fromContainer` and every other field, a missing
    /// position as null.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(target, forKey: .target)
        try container.encodeIfPresent(source, forKey: .source)
        try container.encodeIfPresent(fromContainer, forKey: .fromContainer)
        try container.encode(mask, forKey: .mask)
        try container.encode(file, forKey: .file)
        try container.encode(line, forKey: .line)
        try container.encode(column, forKey: .column)
    }
}
