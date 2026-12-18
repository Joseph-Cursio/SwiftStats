//
//  CrossCheckItem+Details.swift
//  SwiftStatsCore
//
//  The module details of cross-check items (M7b, design §6.6): a module
//  pair one side has, with the index's edge kind, references and files or
//  the syntax side's fact counts, conditions and files; a module value the
//  two sides disagree on, with the one-sided pairs that explain it; and a
//  test target whose syntax edges are out of the index's scope; and a cycle
//  with no equal one on the other side, with the other side's cycles it
//  overlaps.
//

public extension CrossCheckItem {
    /// A module pair only the index has; the JSON writes a missing
    /// `references` as null.
    struct IndexPair: Codable, Hashable, Sendable {
        /// The importing target.
        public let fromModule: String
        /// The module it depends on.
        public let toModule: String
        /// `package` or `dependency`.
        public let edgeKind: String
        /// The edge's reference occurrences; nil for a dependency edge.
        public let references: Int?
        /// The importing files.
        public let files: Int

        /// Writes every field, a missing value as null (by `JSONKey`, as a
        /// module value does).
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: JSONKey.self)
            try container.encode(fromModule, forKey: "fromModule")
            try container.encode(toModule, forKey: "toModule")
            try container.encode(edgeKind, forKey: "edgeKind")
            try container.encode(references, forKey: "references")
            try container.encode(files, forKey: "files")
        }
    }

    /// A module pair only the syntax side has.
    struct SyntaxPair: Codable, Hashable, Sendable {
        /// The importing target.
        public let fromModule: String
        /// The imported module.
        public let toModule: String
        /// The `import`s.
        public let facts: Int
        /// Those under an `#if`.
        public let conditionalFacts: Int
        /// Those `@_exported`.
        public let exportedFacts: Int
        /// The distinct conditions, sorted.
        public let conditions: [String]
        /// The importing files.
        public let files: Int
    }

    /// A module value the two sides disagree on; the JSON writes a
    /// missing value as null (§6.6: "a number or null").
    struct ModuleValue: Codable, Hashable, Sendable {
        /// The target.
        public let module: String
        /// `ceAll`, `cePackage`, `caDirect`, `caTests` or `instability`.
        public let value: String
        /// The syntax side's value; nil when it has none.
        public let syntax: Double?
        /// The index side's value; nil for an instability with no edges.
        public let index: Double?
        /// The one-sided pairs that explain the difference, by importing
        /// target, imported module and side; empty when it is unclassified.
        public let explainedBy: [CrossCheckExplanation]

        /// Writes every field, a missing value as null (by `JSONKey`: the
        /// type is nested too deep for its own `CodingKeys`).
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: JSONKey.self)
            try container.encode(module, forKey: "module")
            try container.encode(value, forKey: "value")
            try container.encode(syntax, forKey: "syntax")
            try container.encode(index, forKey: "index")
            try container.encode(explainedBy, forKey: "explainedBy")
        }
    }

    /// A test target with syntax edges, none of them compared.
    struct TestModule: Codable, Hashable, Sendable {
        /// The test target.
        public let module: String
        /// Its stored syntax edges.
        public let syntaxEdges: Int
    }

    /// A cycle with no equal one on the other side.
    struct Cycle: Codable, Hashable, Sendable {
        /// Its members, in key order.
        public let members: [CrossCheckEndpoint]
        /// The other side's cycles in its overlap group, each by its
        /// members in key order.
        public let overlapping: [[CrossCheckEndpoint]]
    }
}
