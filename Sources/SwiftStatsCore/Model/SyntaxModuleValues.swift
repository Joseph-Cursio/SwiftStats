//
//  SyntaxModuleValues.swift
//  SwiftStatsCore
//
//  One target's module coupling (M7b, design §2.5, §8.3), from
//  SwiftCodeMetrics' package pass over every target's imports, mapped to
//  the target's name: what it imports and what imports it, with and
//  without re-exports, and its instability. They are stored only as a
//  module-scope roll-up's `coupling.module`, so they diff and trend as
//  other roll-up figures do. `importPairs` counts the target's import
//  pairs in `syntaxCoupling.moduleEdges`, self and implicit pairs included.
//

/// The module values of one target.
public struct SyntaxModuleValues: Codable, Hashable, Sendable {
    /// Distinct imported modules other than itself, `Swift`,
    /// `_Concurrency` and `_StringProcessing`.
    public let ceAll: Int
    /// Those that are scanned modules: the package's targets with Swift
    /// sources.
    public let cePackage: Int
    /// The scanned modules it reaches, re-exports followed.
    public let ceWithReexports: Int
    /// Production modules that import it.
    public let caDirect: Int
    /// Modules that reach it, re-exports followed.
    public let caWithReexports: Int
    /// Test modules that import it.
    public let caTests: Int
    /// `cePackage / (caDirect + cePackage)`; nil when both are 0.
    public let instability: Double?
    /// Its import pairs (distinct imported modules as written, itself and
    /// the implicit modules included).
    public let importPairs: Int
}
