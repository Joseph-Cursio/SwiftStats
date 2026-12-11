//
//  CouplingRollup.swift
//  SwiftStatsCore
//
//  A roll-up's SwiftCodeMetrics coupling figures (M7b, design §8.3). The
//  module group is the target's module values, on module-scope roll-ups
//  only; the function and type groups come later (design §12, step 8a).
//  They flatten into `coupling.*` roll-up metrics of the `swiftstats`
//  collector, so they diff and trend without new code.
//

/// The coupling figures of one roll-up.
public struct CouplingRollup: Codable, Hashable, Sendable {
    /// The module's values; nil at project scope.
    public let module: SyntaxModuleValues?
}
