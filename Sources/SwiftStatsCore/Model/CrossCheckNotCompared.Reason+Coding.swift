//
//  CrossCheckNotCompared.Reason+Coding.swift
//  SwiftStatsCore
//
//  How the scan JSON spells why a cross-check holds no items (M7b, design
//  §6.5, §6.6): by the reason's raw value, its camel-case name; a name no
//  reason has doesn't read.
//

extension CrossCheckNotCompared.Reason: Codable {
    /// Reads the reason from its name in `decoder`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let read = Self(rawValue: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "no not-compared reason \(name)")
        }
        self = read
    }

    /// Writes the reason's name to `encoder`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
