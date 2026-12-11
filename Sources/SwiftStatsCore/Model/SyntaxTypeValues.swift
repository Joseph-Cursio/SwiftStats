//
//  SyntaxTypeValues.swift
//  SwiftStatsCore
//
//  One syntax type's values (M7b, design §2.3; table `syntaxType`): a
//  SwiftCodeMetrics type that joined SwiftStats' type records, nominal or
//  extension group, under its identity (design §3.6), with its sizes, its
//  weighted methods, its cohesion and its coupling as SwiftCodeMetrics
//  computes them over the union of every `#if` branch. Where to look is
//  the primary type record's start, or a group's first extension. A value
//  SwiftCodeMetrics didn't compute is null, never 0: `caseCount` for a type
//  that isn't an enum, `lcom4` when SwiftCodeMetrics gives a reason
//  instead, `cycle` for a type in no syntax cycle. The facts the type
//  records already hold (conformances, superclass, extensions) aren't
//  repeated.
//

/// The values of one syntax type.
public struct SyntaxTypeValues: Codable, Hashable, Sendable {
    /// What SwiftCodeMetrics reads the type as, by its raw value.
    public enum Kind: String, Codable, Sendable {
        /// An `actor`.
        case actor
        /// A `class`.
        case classType = "class"
        /// An `enum`.
        case enumType = "enum"
        /// The extensions of a type that isn't the module's.
        case extensionGroup = "extension_group"
        /// A `protocol`.
        case protocolType = "protocol"
        /// A `struct`.
        case structType = "struct"
    }

    /// Why LCOM4 isn't defined for the type, by SwiftCodeMetrics' raw value.
    public enum NullReason: String, Codable, Sendable {
        /// Fewer than two members take part.
        case fewerThanTwoMembers = "fewer_than_two_members"
        /// No member uses the type's state.
        case noStateUse = "no_state_use"
        /// The type has no stored properties.
        case noStoredProperties = "no_stored_properties"
        /// The kind has no cohesion (a protocol, an extension group).
        case notApplicableKind = "not_applicable_kind"
    }

    /// The type's target.
    public let module: String
    /// SwiftCodeMetrics' path of the type, joined with `.`.
    public let typePath: String
    /// The type's file when it is file-scoped; empty otherwise.
    public let typeFile: String
    /// Whether it is a declared type or an extension group.
    public let kindClass: SyntaxTypeIdentity.KindClass
    /// For a local type, the key of its enclosing function's record; empty
    /// otherwise.
    public let localTo: String
    /// What SwiftCodeMetrics reads the type as.
    public let kind: Kind
    /// Whether its target holds tests.
    public let isTest: Bool
    /// The primary type record's file, or a group's first extension's.
    public let file: String
    /// The line that record, or that extension, starts on.
    public let line: Int
    /// Members, `#if` variants merged (for a protocol, its requirements
    /// other than associated types): SwiftCodeMetrics' NOM.
    public let nom: Int
    /// Instance members.
    public let instanceMembers: Int
    /// Static members.
    public let staticMembers: Int
    /// Initialisers.
    public let initialisers: Int
    /// Computed properties.
    public let computedProperties: Int
    /// Subscripts.
    public let subscripts: Int
    /// Its own stored instance properties.
    public let noa: Int
    /// Enum cases; nil when the type isn't an enum.
    public let caseCount: Int?
    /// Weighted methods per class, by cognitive complexity.
    public let wmcCognitive: Int
    /// Weighted methods per class, by decision count.
    public let wmcDecisions: Int
    /// Whether the weights are a protocol's default implementations.
    public let wmcIsDefaults: Bool
    /// Connected components of the members over shared state; nil when
    /// `lcom4NullReason` says why it isn't defined.
    public let lcom4: Int?
    /// Why LCOM4 isn't defined; nil when it is.
    public let lcom4NullReason: NullReason?
    /// Distinct module types named outside the nesting family: the sum of
    /// the four classes below.
    public let ceTotal: Int
    /// Of those, concrete types.
    public let ceConcrete: Int
    /// Of those, protocols.
    public let ceProtocol: Int
    /// Of those, SwiftUI views.
    public let ceView: Int
    /// Of those, case-less enums used as namespaces.
    public let ceNamespace: Int
    /// The targets of the type and its nested types, collapsed to
    /// outermost types.
    public let ceFamily: Int
    /// Types of its own nesting family named.
    public let internalRefs: Int
    /// Distinct names of types outside the package and the platform.
    public let externalNameCount: Int
    /// Distinct names of platform types.
    public let platformNameCount: Int
    /// Distinct module types with an edge to it.
    public let caWithinModule: Int
    /// Names SwiftCodeMetrics couldn't resolve, sorted by `NFC.precedes`.
    public let unresolvedTypeRefs: [String]
    /// Names SwiftCodeMetrics found several types for, sorted by
    /// `NFC.precedes`.
    public let ambiguousTypeRefs: [String]
    /// Whether a known or module-declared attached macro is on the type or
    /// one of its members.
    public let hasKnownAttachedMacro: Bool
    /// The number of the syntax cycle it is in; nil when it is in none.
    public internal(set) var cycle: Int?

    /// The type's identity.
    var identity: SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: module,
            typePath: typePath,
            typeFile: typeFile,
            kindClass: kindClass,
            localTo: localTo
        )
    }
}
