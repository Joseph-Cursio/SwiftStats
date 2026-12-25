//
//  ScopedFile.swift
//  SwiftStatsCore
//
//  A file whose names `PackageScopes` looks up: the modules it imports say
//  which other names it can use. An import in any branch of an `#if` counts.
//  One of a single declaration (`import struct Kit.Box`) says which module's
//  that name is; for other names it counts as one of the whole module, but
//  only when no other module declares them.
//

import SwiftSyntax

/// A source file, by what it imports.
struct ScopedFile {
    /// Its module's name.
    let module: String
    /// Its path from the package's root.
    let path: String
    /// The modules it imports, one declaration of each at least.
    let imports: Set<String>
    /// Those it imports whole.
    let whole: Set<String>
    /// The modules it imports a single declaration of, by its name.
    let single: [String: Set<String>]
    /// Those it imports as `@testable`, whose internal names it can use.
    let testable: Set<String>
    /// Those it re-exports (`@_exported`).
    let exports: Set<String>
}
