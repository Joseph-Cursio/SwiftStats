//
//  SyntaxTypeEdge.swift
//  SwiftStatsCore
//
//  One syntax type edge (M7b, design §2.4; table `syntaxTypeEdge`): a
//  SwiftCodeMetrics type edge whose two endpoints joined type records,
//  within one module, with why the source depends on the target and the
//  target's class, as SwiftCodeMetrics gives them. Its type references are
//  credited to it: how many, whether every one spells the target through a
//  typealias, how many are inside an `#if`, and the first one that has a
//  position. SwiftCodeMetrics'
//  provenance and resolution are constant on the syntax side and aren't
//  kept.
//

/// One edge between two syntax types of a module.
public struct SyntaxTypeEdge: Codable, Hashable, Sendable {
    /// Why the source depends on the target, by SwiftCodeMetrics' raw value.
    public enum Kind: String, Codable, Sendable {
        /// Named in a body.
        case body
        /// Named in an enum case's payload.
        case casePayload = "case_payload"
        /// Conformed to.
        case conformance
        /// Named in a generic constraint.
        case constraint
        /// Inherited from.
        case inheritance
        /// Refined, by a protocol.
        case refinement
        /// Named in a signature.
        case signature
        /// The type of a stored property.
        case storedProperty = "stored_property"
        /// Named by a typealias.
        case typeAlias = "typealias"
        /// A property wrapper.
        case wrapper
    }

    /// The target's class, which splits `ce`, by SwiftCodeMetrics' raw value.
    public enum TargetClass: String, Codable, Sendable {
        /// A concrete type.
        case concrete
        /// A case-less enum used as a namespace.
        case namespace
        /// A protocol.
        case protocolType = "protocol"
        /// A SwiftUI view.
        case view
    }

    /// The JSON keys: the endpoints are `from` and `to`.
    private enum CodingKeys: String, CodingKey {
        case aliasOnly
        case conditionalReferences
        case file
        case kinds
        case line
        case references
        case source = "from"
        case target = "to"
        case targetClass
        case weakOrUnowned
    }

    /// The source type (JSON `from`).
    public let source: SyntaxTypeIdentity
    /// The target type (JSON `to`).
    public let target: SyntaxTypeIdentity
    /// Why the source depends on the target, sorted by raw value.
    public let kinds: [Kind]
    /// The target's class; nil when SwiftCodeMetrics gives none.
    public let targetClass: TargetClass?
    /// Whether the dependency is held `weak` or `unowned`.
    public let weakOrUnowned: Bool
    /// The type references credited to the edge.
    public let references: Int
    /// Whether at least one reference is credited and every one spells the
    /// target through a typealias.
    public let aliasOnly: Bool
    /// The credited references written inside an `#if`, whichever clause;
    /// nil in a snapshot from before scan schema 13, which didn't count
    /// them.
    public let conditionalReferences: Int?
    /// The file of the first credited reference that has a position, by
    /// file in code point order, then offset; nil when none has one.
    public let file: String?
    /// That reference's line; nil when none has a position.
    public let line: Int?
}
