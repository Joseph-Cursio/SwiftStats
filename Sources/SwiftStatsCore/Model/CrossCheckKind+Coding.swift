//
//  CrossCheckKind+Coding.swift
//  SwiftStatsCore
//
//  How the scan JSON spells a cross-check kind (M7b, design §6.6): by its
//  raw value, the camel-case name; a name no kind has doesn't read.
//

extension CrossCheckKind: Codable {
    /// Reads the kind from its name in `decoder`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let read = Self(rawValue: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "no cross-check kind \(name)")
        }
        self = read
    }

    /// Writes the kind's name to `encoder`.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
