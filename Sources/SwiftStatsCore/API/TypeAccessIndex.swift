//
//  TypeAccessIndex.swift
//  SwiftStatsCore
//
//  What caps the members of each type a module declares (PRD §7.5, M5),
//  so an extension's members can be capped by the type they extend, as
//  Swift caps them, whichever file declares it. A type's members are
//  capped by its effective level, worked out with the scope rules
//  (`AccessScope`) through every type or extension it is nested in; a
//  `private` type at file scope caps them at `fileprivate`. An extension
//  names a type by its path as written, generic arguments dropped, a `->`
//  inside them closing no bracket (`Box<() -> Void>` is `Box`, decided
//  2026-12-01); the declaration in the extension's own file wins, and a
//  file-scoped type of another file is never the one meant. The names an
//  extension's `where` clause can use alone follow the same rule: neither
//  such a type's names count, nor those another file nests as `private` or
//  `fileprivate` in a type both files see. Paths are told
//  apart by their bytes, as Swift tells names apart: `É` as one scalar and
//  `E` with a combining accent are two types, equal to `String`'s `==`.
//

import SwiftSyntax

/// The member caps of a module's types, by path.
struct TypeAccessIndex {
    /// What a type is declared in.
    private enum Parent {
        /// The file's own scope.
        case file
        /// The type at this path.
        case type(String)
        /// An extension of the type at this path, with the level it writes.
        case extended(String, written: AccessLevel?)

        /// The path of the type it is or extends; nil for the file.
        var path: String? {
            switch self {
            case .file:
                return nil

            case .type(let path), .extended(let path, _):
                return path
            }
        }
    }

    /// One declaration of a type.
    private struct Declaration {
        /// Its file.
        let file: String
        /// The level it writes.
        let written: AccessLevel?
        /// What it is declared in.
        let parent: Parent
        /// Its generic parameters, and whether it may inherit names.
        let names: ExtendedTypeNames
    }

    /// The names one file nests in a type, in it or in its extensions.
    private struct Nested {
        /// The file.
        let file: String
        /// All of them.
        var names = ExtendedTypeNames()
        /// Those not written `private` or `fileprivate`, which other files
        /// see too.
        var shared = ExtendedTypeNames()
    }

    /// Collects one file's type declarations.
    private final class Collector: SyntaxVisitor {
        /// The declarations found, by their paths' bytes.
        private(set) var declarations: [[UInt8]: [Declaration]] = [:]
        /// The names nested in each type, by its path's bytes.
        private(set) var nested: [[UInt8]: Nested] = [:]
        /// The file walked.
        private let file: String
        /// The open types and extensions, outermost first.
        private var parents: [Parent] = []

        /// A collector for `file`.
        init(file: String) {
            self.file = file
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            enter(node.name, node.modifiers, node.genericParameterClause)
        }

        override func visitPost(_: StructDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            enter(node.name, node.modifiers, node.genericParameterClause, mayInherit: node.inheritanceClause != nil)
        }

        override func visitPost(_: ClassDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            enter(node.name, node.modifiers, node.genericParameterClause)
        }

        override func visitPost(_: EnumDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
            enter(node.name, node.modifiers, node.genericParameterClause)
        }

        override func visitPost(_: ActorDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
            // `protocol Coins where Self: Money` inherits as `: Money` does.
            let inherits = node.inheritanceClause != nil
                || ExtendedTypeNames.isSelfConstrained(by: node.genericWhereClause)
            return enter(node.name, node.modifiers, nil, mayInherit: inherits)
        }

        override func visitPost(_: ProtocolDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            let extended = TypeAccessIndex.unspecialized(CanonicalText.render(node.extendedType))
            parents.append(.extended(extended, written: AccessLevel.written(in: node.modifiers)))
            return .visitChildren
        }

        override func visitPost(_: ExtensionDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            addToParent(node.name, node.modifiers)
            return .skipChildren
        }

        override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
            addToParent(node.name, node.modifiers)
            return .skipChildren
        }

        /// A top-level statement holds only local types.
        override func visit(_ node: CodeBlockItemSyntax) -> SyntaxVisitorContinueKind {
            node.item.is(DeclSyntax.self) ? .visitChildren : .skipChildren
        }

        override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        /// A closure in an enum case's default value, or in an attribute's
        /// argument, holds only local types.
        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        /// Adds `name`, declared with `modifiers`, to the names nested in
        /// the type or extension it is in, whose level it takes when it
        /// writes none.
        private func addToParent(_ name: TokenSyntax, _ modifiers: DeclModifierListSyntax) {
            guard let parent = parents.last, let path = parent.path else {
                return
            }
            let key = Array(path.utf8)
            nested[key, default: Nested(file: file)].names.insert(name.text)
            var level = AccessLevel.written(in: modifiers)
            if case .extended(_, let written) = parent {
                level = level ?? written
            }
            if level.map({ $0 > .fileprivate }) ?? true {
                nested[key, default: Nested(file: file)].shared.insert(name.text)
            }
        }

        /// Records a type declared with `modifiers` and `parameters`, that
        /// may inherit type names, and opens its scope.
        private func enter(
            _ name: TokenSyntax,
            _ modifiers: DeclModifierListSyntax,
            _ parameters: GenericParameterClauseSyntax?,
            mayInherit: Bool = false
        ) -> SyntaxVisitorContinueKind {
            addToParent(name, modifiers)
            let parent = parents.last ?? .file
            let path = parent.path.map { $0 + "." + name.text } ?? name.text
            let declaration = Declaration(
                file: file,
                written: AccessLevel.written(in: modifiers),
                parent: parent,
                names: ExtendedTypeNames(parameters: parameters, mayInherit: mayInherit)
            )
            let key = Array(path.utf8)
            declarations[key, default: []].append(declaration)
            parents.append(.type(path))
            return .visitChildren
        }

        deinit {
            // Nothing to release: the collector holds only value types.
        }
    }

    /// Each type's declarations, by its path's bytes.
    private let declarations: [[UInt8]: [Declaration]]
    /// What each file nests in each type, by its path's bytes.
    private let nested: [[UInt8]: [Nested]]

    /// An index of no types: nothing caps an extension's members.
    init() {
        declarations = [:]
        nested = [:]
    }

    /// The index of the types declared in `files`, one module's.
    init(files: [(path: String, tree: SourceFileSyntax)]) {
        var found: [[UInt8]: [Declaration]] = [:]
        var foundNested: [[UInt8]: [Nested]] = [:]
        for file in files {
            let collector = Collector(file: file.path)
            collector.walk(file.tree)
            found.merge(collector.declarations) { $0 + $1 }
            foundNested.merge(collector.nested.mapValues { [$0] }) { $0 + $1 }
        }
        declarations = found
        nested = foundNested
    }

    /// `path` without generic arguments: `Outer.Inner` for `Outer<T>.Inner<U>`,
    /// and `Box` for `Box<() -> Void>`, since the `>` of a `->` closes no
    /// bracket (decided 2026-12-01).
    static func unspecialized(_ path: String) -> String {
        var depth = 0
        var result = ""
        var previous: Character?
        for character in path {
            if character == "<" {
                depth += 1
            } else if character == ">", previous != "-" {
                depth -= 1
            } else if depth == 0 {
                result.append(character)
            }
            previous = character
        }
        return result
    }

    /// What caps the members of the type an extension in `file` extends,
    /// written `type`; nil when the module declares no such type.
    func memberCap(ofExtended type: String, in file: String) -> AccessLevel? {
        memberCap(of: Self.unspecialized(type), in: file)
    }

    /// The names the `where` clause of an extension in `file` of the type
    /// written `type` can use alone: the type's own and the parameters of
    /// the types around it; nil when neither the module, as far as `file`
    /// sees it, nor the standard library's list has the type.
    func names(ofExtended type: String, in file: String) -> ExtendedTypeNames? {
        let path = Self.unspecialized(type)
        let seen = declarations(at: path, in: file)
        guard var known = seen.isEmpty ? ExtendedTypeNames.standard(path) : ExtendedTypeNames() else {
            return nil
        }
        for names in seen.map(\.names) + nestedNames(at: path, in: file) {
            known.formUnion(names)
        }
        for parent in seen.compactMap(\.parent.path) {
            if let outer = names(ofExtended: parent, in: file) {
                known.addParameters(of: outer)
            }
        }
        return known
    }

    /// The names nested in the type at `path` that `file` sees: all of its
    /// own, and what each other file shares, unless that file nests it in a
    /// private type of its own at that path. (When `file` has such a type,
    /// that already caps the members of its extensions.)
    private func nestedNames(at path: String, in file: String) -> [ExtendedTypeNames] {
        (nested[Array(path.utf8)] ?? []).compactMap { one in
            if one.file == file {
                return one.names
            }
            return hasOwnType(at: path, in: one.file) ? nil : one.shared
        }
    }

    /// Whether the type at `path`, as `file` means it, is one that no other
    /// file sees.
    private func hasOwnType(at path: String, in file: String) -> Bool {
        declarations(at: path, in: file).contains { memberCap(of: $0) <= .fileprivate }
    }

    /// The declarations of the type at `path` that `file` means: its own,
    /// else those of other files, whose file-scoped types it doesn't see.
    private func declarations(at path: String, in file: String) -> [Declaration] {
        let found = declarations[Array(path.utf8)] ?? []
        let local = found.filter { $0.file == file }
        return local.isEmpty ? found.filter { memberCap(of: $0) > .fileprivate } : local
    }

    /// What caps the members of the type at `path`, as `file` means it.
    private func memberCap(of path: String, in file: String) -> AccessLevel? {
        declarations(at: path, in: file).map(memberCap(of:)).max()
    }

    /// What caps the members of `declaration`. A parent's path is a strict
    /// prefix of its own, so this ends.
    private func memberCap(of declaration: Declaration) -> AccessLevel {
        let scope: AccessScope
        switch declaration.parent {
        case .file:
            scope = .file

        case .type(let parent):
            let cap = memberCap(of: parent, in: declaration.file) ?? .open
            scope = AccessScope(defaultLevel: .internal, defaultIsWritten: false, cap: cap)

        case let .extended(type, written):
            scope = AccessScope.file.members(
                ofExtensionWritten: written,
                typeCap: memberCap(of: type, in: declaration.file)
            )
        }
        let level = scope.level(written: declaration.written)
        // A `private` type's members are visible in its enclosing scope:
        // the whole file when it is at file scope.
        if case .file = declaration.parent, level == .private {
            return .fileprivate
        }
        return level
    }
}
