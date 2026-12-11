//
//  SyntaxModuleEdge.swift
//  SwiftStatsCore
//
//  One import pair of the syntax side (M7b, design §2.5; table
//  `syntaxModuleEdge`): every `import` SwiftCodeMetrics read from one
//  target's files of one module, self-imports and the implicit modules
//  included, counted by how many there are, how many sit under an `#if`
//  and how many are `@_exported`, with the distinct conditions and the
//  importing files. A package module is named by its target, any other by
//  the module as imported.
//

/// One target's imports of one module.
public struct SyntaxModuleEdge: Codable, Hashable, Sendable {
    /// The importing target.
    public let fromModule: String
    /// The imported module: a target name for a package module, else the
    /// module as imported.
    public let toModule: String
    /// The imports.
    public let facts: Int
    /// Those under an `#if`.
    public let conditionalFacts: Int
    /// Those that are `@_exported`.
    public let exportedFacts: Int
    /// The distinct `#if` conditions, sorted by `NFC.precedes`.
    public let conditions: [String]
    /// The distinct importing files.
    public let files: Int
}
