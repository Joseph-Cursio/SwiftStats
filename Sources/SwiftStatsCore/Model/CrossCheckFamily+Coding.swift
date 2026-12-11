//
//  CrossCheckFamily+Coding.swift
//  SwiftStatsCore
//
//  How the scan JSON spells a cross-check family (M7b, design §6.6): by its
//  raw value, the camel-case name; a name no family has doesn't read.
//

extension CrossCheckFamily: Codable {
    /// Reads the family from its name in `decoder`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let read = Self(rawValue: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "no cross-check family \(name)")
        }
        self = read
    }

    /// Writes the family's name to `encoder`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
