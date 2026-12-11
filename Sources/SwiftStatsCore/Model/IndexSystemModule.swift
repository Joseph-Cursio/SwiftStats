//
//  IndexSystemModule.swift
//  SwiftStatsCore
//
//  A system module one of the package's targets depends on, from the T1
//  build's index (M7b, design §5.4, choice 8): the `isSystem` module
//  dependencies of the units `ModuleEdges` reads, which M7's module edges
//  leave out.
//

/// One target's dependency on a system module.
public struct IndexSystemModule: Codable, Hashable, Sendable {
    /// The package target.
    public let module: String
    /// The system module it depends on.
    public let systemModule: String

    /// Creates the pair. Fields are documented on their properties.
    public init(module: String, systemModule: String) {
        self.module = module
        self.systemModule = systemModule
    }
}
