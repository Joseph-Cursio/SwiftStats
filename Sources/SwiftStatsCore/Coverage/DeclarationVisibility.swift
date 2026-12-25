//
//  DeclarationVisibility.swift
//  SwiftStatsCore
//
//  Which files can use a declaration, for `PackageScopes`: by the access
//  level it writes, else its extension's, a protocol's members having the
//  protocol's. The level of the types around it isn't looked at, since what
//  can't name those can't get to it.
//

import SwiftSyntax

/// Where a declaration can be used.
struct DeclarationVisibility {
    /// The file it is in.
    let file: ScopedFile
    /// Its access level.
    let level: AccessLevel

    /// Whether only its own file can use it.
    var isFilePrivate: Bool {
        level <= .fileprivate
    }

    /// What can use a declaration in `file` whose level is `level`.
    init(file: ScopedFile, level: AccessLevel) {
        self.file = file
        self.level = level
    }

    /// What can use `declaration`, which is in `file`.
    init(of declaration: Syntax, in file: ScopedFile) {
        let written = declaration.asProtocol(WithModifiersSyntax.self).flatMap { AccessLevel.written(in: $0.modifiers) }
        self.init(file: file, level: written ?? Self.defaultLevel(of: declaration))
    }

    /// The level `declaration` has when it writes none.
    private static func defaultLevel(of declaration: Syntax) -> AccessLevel {
        var current = declaration.parent
        while let node = current {
            if let group = node.asProtocol(DeclGroupSyntax.self) {
                if node.is(ProtocolDeclSyntax.self) {
                    return .public
                }
                let written = node.is(ExtensionDeclSyntax.self) ? AccessLevel.written(in: group.modifiers) : nil
                return written ?? .internal
            }
            current = node.parent
        }
        return .internal
    }

    /// Whether `other` can use the declaration, if it can see its module.
    func isVisible(from other: ScopedFile) -> Bool {
        if other.path == file.path {
            return true
        }
        guard isFilePrivate == false else {
            return false
        }
        return other.module == file.module || level >= .package || other.testable.contains(file.module)
    }
}
