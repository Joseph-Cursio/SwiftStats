//
//  DeclarationScope.swift
//  SwiftStatsCore
//
//  What a type or typealias is declared in, for `PackageScopes`: a module,
//  a file for one only its file can name, a block of code, or a type, which
//  is known by its name in what it is declared in. An extension's scope is
//  that of the type it extends.
//

import SwiftSyntax

/// A scope that declares names.
struct DeclarationScope: Hashable {
    /// The module it is in; empty for a type no file of the package declares.
    let module: String
    /// The names of what it is in and its own, outermost first; empty for
    /// the module itself. A block of code and a file are named by a path.
    let path: [String]

    /// The scope of what only `file` can name.
    init(file: ScopedFile) {
        self.init(module: file.module, path: [file.path])
    }

    /// The scope of the code `node` of `file` when that declares names only
    /// it can use, as a function's body does; nil for any other node.
    init?(block node: Syntax, in file: ScopedFile) {
        guard node.is(CodeBlockItemListSyntax.self), let parent = node.parent,
              parent.is(SourceFileSyntax.self) == false, parent.is(IfConfigClauseSyntax.self) == false else {
            return nil
        }
        self.init(module: file.module, path: ["\(file.path):\(node.position.utf8Offset)"])
    }

    /// The scope named `path` in `module`.
    init(module: String, path: [String]) {
        self.module = module
        self.path = path
    }

    /// Whether a type or an extension is around `node`.
    static func isNested(_ node: Syntax) -> Bool {
        var current = node.parent
        while let ancestor = current {
            if ancestor.isProtocol(DeclGroupSyntax.self) {
                return true
            }
            current = ancestor.parent
        }
        return false
    }

    /// The scope named `names` in this one.
    func adding(_ names: [String]) -> Self {
        Self(module: module, path: path + names)
    }
}
