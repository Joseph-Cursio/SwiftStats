//
//  IndexEdgeLists.swift
//  SwiftStatsCore
//
//  M7b's two index lists (design §5.4): every non-test referrer of a
//  production type, in design §5.4's order, and each target's system
//  modules, by target, then module, in NFC by bytes. They are held
//  together because one thing decides whether a report has them: the
//  `index` run's options holding an `edges:` rule (§5.4 "Presence", C9),
//  never how many rows there are. The scan JSON writes them as the
//  `index` block's `typeEdges` and `systemModules`.
//

/// The index's type edges and system modules.
public struct IndexEdgeLists: Hashable, Sendable {
    /// Every non-test referrer of a production type, in design §5.4's
    /// order.
    public let typeEdges: [IndexTypeEdge]
    /// Each target's system modules, by target, then module.
    public let systemModules: [IndexSystemModule]

    /// Creates the lists. Fields are documented on their properties.
    public init(typeEdges: [IndexTypeEdge], systemModules: [IndexSystemModule]) {
        self.typeEdges = typeEdges
        self.systemModules = systemModules
    }
}
