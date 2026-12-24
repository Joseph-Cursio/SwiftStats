//
//  CrossCheckFacts+Parts.swift
//  SwiftStatsCore
//
//  The plain values `CrossCheckFacts` holds (M7b, design §6.1): a target's
//  name and whether it is a test or plugin target; a syntax type's identity
//  and where it is; a syntax edge's endpoints and the facts the rules read;
//  a `typeEdge` row by M7's three-part keys, its mask parsed; a type
//  record's place, `isLocal` and `#if`; and a function record's enclosing type.
//

extension CrossCheckFacts {
    /// A package target.
    struct Target: Hashable, Sendable {
        /// Its name.
        let name: String
        /// Whether it is a test target.
        let isTest: Bool
        /// Whether it is a plugin target.
        let isPlugin: Bool
    }

    /// A syntax type.
    struct SyntaxType: Hashable, Sendable {
        /// Its identity.
        let identity: SyntaxTypeIdentity
        /// Whether its target is a test target.
        let isTest: Bool
        /// Its primary record's file, or its group's first extension's.
        let file: String
        /// That record's start line.
        let line: Int

        /// Its key: the identity without `localTo`.
        var key: CrossCheckKey {
            CrossCheckKey(identity)
        }
    }

    /// A stored syntax edge.
    struct SyntaxEdge: Hashable, Sendable {
        /// Its source.
        let source: SyntaxTypeIdentity
        /// Its target.
        let target: SyntaxTypeIdentity
        /// Its edge kinds' raw values, sorted.
        let kinds: [String]
        /// Its target class's raw value.
        let targetClass: String?
        /// Whether every credited reference spells through a typealias.
        let aliasOnly: Bool
        /// Its credited references.
        let references: Int
        /// Those inside an `#if`; nil when they weren't counted.
        let conditionalReferences: Int?
        /// Its first credited reference's file.
        let file: String?
        /// That reference's line.
        let line: Int?
    }

    /// A `typeEdge` row: a non-test referrer of a production type.
    struct TypeEdge: Hashable, Sendable {
        /// The referenced type's key.
        let target: CrossCheckKey
        /// The referring owner's key; nil for a container.
        let source: CrossCheckKey?
        /// The referring container's description; nil for an owner.
        let container: String?
        /// The OR of its references' bits.
        let mask: TypeEdgeMask
        /// The first reference's file.
        let file: String?
        /// Its line.
        let line: Int?
        /// Its column.
        let column: Int?
    }

    /// A type record, as the cross-check's rules 1 and 13 read it.
    struct TypeRecord: Hashable, Sendable {
        /// Its target.
        let module: String
        /// Its dotted name.
        let name: String
        /// Its file.
        let file: String
        /// Whether it is an extension.
        let isExtension: Bool
        /// Whether it is declared in a function, accessor or closure body.
        let isLocal: Bool
        /// Its range.
        let range: SourceSpan
        /// Whether it sits under an `#if`.
        let hasIfConfig: Bool
    }

    /// A function record's enclosing type.
    struct FunctionType: Hashable, Sendable {
        /// Its target.
        let module: String
        /// Its enclosing type's path; nil when none encloses it.
        let typePath: String?
        /// Its enclosing type's file when file-scoped.
        let typeFile: String?
        /// The key of the record it is nested in, for a nested function, a
        /// local type's method or a subscript's accessor; nil otherwise.
        var parentKey: String?
    }
}
