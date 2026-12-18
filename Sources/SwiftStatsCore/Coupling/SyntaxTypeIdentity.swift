//
//  SyntaxTypeIdentity.swift
//  SwiftStatsCore
//
//  How the scan names a syntax type (M7b, design §3.6): its target, its
//  SwiftCodeMetrics path joined with dots, each name with the backticks its
//  type record writes (erratum E12), its file when it is
//  file-scoped, whether it is a nominal type or an extension group, and,
//  for a local type, the key of the SwiftStats record of its enclosing
//  function. SwiftCodeMetrics keys each of its types uniquely, and each
//  part maps one to one, so identities are unique within a scan. For a
//  nominal type that isn't local or nested in an extension, the first
//  three parts are M7's `TypeIdentity`. Identities are ordered as lists of
//  their parts in code point order, which gives the syntax types their
//  ordinals and the cycles their members' order. Two identities are equal
//  when their parts are equal strings, so spellings that differ only in
//  normal form are one identity: SwiftCodeMetrics' own type keys compare
//  that way and merge such types, and `KeyCollisions` treats record keys
//  (which `localTo` holds) the same way.
//

/// One syntax type's identity.
public struct SyntaxTypeIdentity: Codable, Hashable, Sendable {
    /// Whether a syntax type is a declared type or an extension group.
    public enum KindClass: String, Codable, Sendable {
        /// The extensions of one type that isn't the module's, gathered by
        /// SwiftCodeMetrics under the extended type's resolved path
        /// (`extensionGroup`).
        case group = "extensionGroup"
        /// A class, enum, protocol, struct or actor the module declares.
        case nominal
    }

    /// The type's target.
    public let module: String
    /// SwiftCodeMetrics' path of the type, joined with `.`, a nominal
    /// type's names spelled as its type record spells them.
    public let typePath: String
    /// The type's file when it is file-scoped; empty otherwise.
    public let typeFile: String
    /// Whether it is a declared type or an extension group.
    public let kindClass: KindClass
    /// For a local type, the SwiftStats key of its enclosing function's
    /// record (or SwiftCodeMetrics' key when that function joins no
    /// record); empty otherwise.
    public let localTo: String

    /// The identity's parts, in order, for comparing.
    var parts: [String] {
        [module, typePath, typeFile, kindClass.rawValue, localTo]
    }

    /// Whether `lhs` comes before `rhs`: their parts compared one by one in
    /// code point order.
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        CodePointOrder.precedes(lhs.parts, rhs.parts)
    }
}
