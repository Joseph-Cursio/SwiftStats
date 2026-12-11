//
//  CrossCheckExplanation.swift
//  SwiftStatsCore
//
//  One module pair item that explains a module value item (M7b, design
//  §6.3.1): the pair, and the side that has it.
//

/// A one-sided module pair feeding a module value's difference.
public struct CrossCheckExplanation: Codable, Hashable, Sendable {
    /// The importing target.
    public let fromModule: String
    /// The imported module.
    public let toModule: String
    /// The side holding the pair.
    public let side: CrossCheckSide
}
