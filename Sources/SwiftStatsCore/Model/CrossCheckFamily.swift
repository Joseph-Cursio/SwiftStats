//
//  CrossCheckFamily.swift
//  SwiftStatsCore
//
//  The families of cross-check items (M7b, design §6.2, §6.6), one spelling
//  and one order everywhere (items, `agreements`, `countsBySide`; O7):
//  module pairs, module values, type edges, `caWithinModule` referrers,
//  cycles, and the test modules whose syntax edges are out of scope.
//

/// One family of cross-check items.
public enum CrossCheckFamily: String, CaseIterable, Sendable {
    /// Cycle memberships.
    case cycles
    /// Type edges between production types.
    case edges
    /// Module pairs.
    case modulePairs
    /// Module values (Ce, Ca, I).
    case moduleValues
    /// `caWithinModule` referrers.
    case referrers
    /// Test targets with syntax edges.
    case testModules

    /// Every family in its order.
    public static let listed: [Self] = [.modulePairs, .moduleValues, .edges, .referrers, .cycles, .testModules]
    /// The families `agreements` counts: every one but `testModules`, which
    /// has no index counterpart to agree with.
    public static let agreeing: [Self] = [.modulePairs, .moduleValues, .edges, .referrers, .cycles]

    /// Its place in the order, from 0.
    var rank: Int {
        Self.listed.firstIndex(of: self) ?? Self.listed.count
    }
}
