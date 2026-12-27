//
//  AccessScope.swift
//  SwiftStatsCore
//
//  The access rules of one level of nesting (PRD §7.5), shared by the API
//  surface's declarations and the function records' access (M5), so the
//  two can't disagree: a declaration's effective level is what it writes,
//  or its scope's default, capped by the scope. A type's members are
//  capped by the type (a `private` type at file scope by `fileprivate`,
//  since its members are visible in the whole file); an extension's
//  modifier becomes its members' default, `private` reading as
//  `fileprivate`, and what caps them is the type it extends, when the
//  module declares it (`TypeAccessIndex`), as Swift caps them: an explicit
//  `public` member of a `private` extension of a public type is exported,
//  one of a plain extension of an internal type is not. A `where` clause
//  with a requirement that is a private type of the file caps them at
//  `fileprivate`.
//

import SwiftSyntax

/// What a declaration's scope does to its access level.
struct AccessScope {
    /// The file's own scope: members default to `internal` and nothing caps them.
    static let file = Self(defaultLevel: .internal, defaultIsWritten: false, cap: .open)

    /// The level an unmodified member gets (`internal`, or an extension's).
    let defaultLevel: AccessLevel
    /// Whether that default came from an extension's modifier.
    let defaultIsWritten: Bool
    /// The most visible level a member can have here.
    let cap: AccessLevel

    /// The effective level of a declaration here that writes `written`.
    func level(written: AccessLevel?) -> AccessLevel {
        min(written ?? defaultLevel, cap)
    }

    /// The effective level of a declaration here with `modifiers`.
    func level(of modifiers: DeclModifierListSyntax) -> AccessLevel {
        level(written: AccessLevel.written(in: modifiers))
    }

    /// The scope of the members of a type declared here at `access`;
    /// `isAtFileScope` when this is the file's own scope.
    func members(ofTypeAt access: AccessLevel, isAtFileScope: Bool) -> Self {
        // A `private` type's members are visible in its enclosing scope:
        // the whole file when it is at file scope.
        let typeCap = access == .private && isAtFileScope ? AccessLevel.fileprivate : access
        return Self(defaultLevel: .internal, defaultIsWritten: false, cap: typeCap)
    }

    /// The scope of the members of `node`, an extension declared here in
    /// `file`, of a type that `types`, the module's, may hold and cap. A
    /// `where` clause that requires one of `fileScopedNames`, the names of
    /// its file's private types, caps them too.
    func members(
        of node: ExtensionDeclSyntax,
        in file: String,
        types: TypeAccessIndex,
        fileScopedNames: FileScopedNames
    ) -> Self {
        let typeCap = types.memberCap(ofExtendedBy: node, in: file)
        let isLimited = fileScopedNames.areRequired(
            by: node,
            inside: types.names(ofExtendedBy: node, in: file),
            nested: types.privateNames(ofExtendedBy: node, in: file)
        )
        return members(
            ofExtensionWritten: AccessLevel.written(in: node.modifiers),
            typeCap: isLimited ? min(typeCap ?? .open, .fileprivate) : typeCap
        )
    }

    /// The scope of the members of an extension declared here that writes
    /// `written`, of a type whose members `typeCap` caps; nil when the
    /// module declares no such type.
    func members(ofExtensionWritten written: AccessLevel?, typeCap: AccessLevel?) -> Self {
        // The extension's modifier sets only the default: its members are
        // capped by the type, not by it.
        let capped = min(cap, typeCap ?? .open)
        guard let written else {
            return Self(defaultLevel: .internal, defaultIsWritten: false, cap: capped)
        }
        // Members of a `private` extension are `fileprivate`.
        return Self(defaultLevel: max(written, .fileprivate), defaultIsWritten: true, cap: capped)
    }
}
