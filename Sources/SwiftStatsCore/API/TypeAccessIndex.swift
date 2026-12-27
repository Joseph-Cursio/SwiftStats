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
//  names a type by its path, generic arguments dropped, a `->` inside them
//  closing no bracket (`Box<() -> Void>` is `Box`, decided 2026-12-01),
//  with its module or by a typealias too (`ExtendedTypePaths`, 2026-12-27);
//  the declaration in the extension's own file wins, and a
//  file-scoped type of another file is never the one meant. The names an
//  extension's `where` clause can use alone follow the same rule: neither
//  such a type's names count, nor those another file nests as `private` or
//  `fileprivate` in a type both files see, nor those nested under an `#if`
//  that isn't compiled when the extension is (`BuildConditions`). Paths are
//  told apart by their bytes, as Swift tells names apart: `É` as one scalar
//  and `E` with a combining accent are two types, equal to `String`'s `==`.
//

import SwiftSyntax

/// The member caps of a module's types, by path.
struct TypeAccessIndex {
    /// What a type is declared in.
    private enum Parent {
        /// The file's own scope.
        case file
        /// The type at this path, as written.
        case type(String)
        /// An extension of the type at this path, as written, with the
        /// level it writes.
        case extended(String, written: AccessLevel?)

        /// Whether it is an extension.
        var isExtension: Bool {
            if case .extended = self { true } else { false }
        }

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
        /// Its name.
        let name: String
        /// Its file.
        let file: String
        /// The level it writes.
        let written: AccessLevel?
        /// What it is declared in.
        let parent: Parent
        /// Its generic parameters, and whether it may inherit names.
        let names: ExtendedTypeNames
    }

    /// Collects one file's type declarations.
    private final class Collector: SyntaxVisitor {
        /// The declarations found.
        private(set) var declarations: [Declaration] = []
        /// The names declared for them, for typealiases and for associated
        /// types.
        private(set) var names: [NamedType] = []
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
            let extended = ExtendedTypePaths.written(node.extendedType)
            parents.append(.extended(extended, written: AccessLevel.written(in: node.modifiers)))
            return .visitChildren
        }

        override func visitPost(_: ExtensionDeclSyntax) {
            parents.removeLast()
        }

        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            addName(node.name, node.modifiers, value: ExtendedTypePaths.written(node.initializer.value))
            return .skipChildren
        }

        override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
            addName(node.name, node.modifiers)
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

        /// Adds `name`, declared with `modifiers`, a typealias of the type
        /// written `value` when it has one. It takes the level of the
        /// extension it is in when it writes none.
        private func addName(_ name: TokenSyntax, _ modifiers: DeclModifierListSyntax, value: String? = nil) {
            var level = AccessLevel.written(in: modifiers)
            if case .extended(_, let written) = parents.last {
                level = level ?? written
            }
            names.append(NamedType(
                name: name.text,
                parent: parents.last?.path,
                depthInExtension: parents.lastIndex { $0.isExtension }.map { parents.count - 1 - $0 },
                file: file,
                isShared: level.map { $0 > .fileprivate } ?? true,
                conditions: BuildConditions(around: Syntax(name)),
                value: value
            ))
        }

        /// Records a type declared with `modifiers` and `parameters`, that
        /// may inherit type names, and opens its scope.
        private func enter(
            _ name: TokenSyntax,
            _ modifiers: DeclModifierListSyntax,
            _ parameters: GenericParameterClauseSyntax?,
            mayInherit: Bool = false
        ) -> SyntaxVisitorContinueKind {
            addName(name, modifiers)
            let parent = parents.last ?? .file
            declarations.append(Declaration(
                name: name.text,
                file: file,
                written: AccessLevel.written(in: modifiers),
                parent: parent,
                names: ExtendedTypeNames(parameters: parameters, mayInherit: mayInherit)
            ))
            parents.append(.type(parent.path.map { $0 + "." + name.text } ?? name.text))
            return .visitChildren
        }

        deinit {
            // Nothing to release: the collector holds only value types.
        }
    }

    /// Which type each path means.
    private let paths: ExtendedTypePaths
    /// Each type's declarations, by its path.
    private let declarations: [[SpelledName]: [Declaration]]
    /// The names nested in each type, by its path.
    private let nested: [[SpelledName]: [NamedType]]

    /// An index of no types: nothing caps an extension's members.
    init() {
        self.init(files: [], module: nil)
    }

    /// The index of the types declared in `files`, those of `module`, whose
    /// name is nil when unknown.
    init(files: [(path: String, tree: SourceFileSyntax)], module: String?) {
        let collectors = files.map { file in
            let collector = Collector(file: file.path)
            collector.walk(file.tree)
            return collector
        }
        let names = collectors.flatMap(\.names)
        let resolved = ExtendedTypePaths(names, module: module)
        paths = resolved
        declarations = Dictionary(grouping: collectors.flatMap(\.declarations)) { declaration in
            let parent = declaration.parent.path.map { resolved.path(of: $0, in: declaration.file) } ?? []
            return parent + [SpelledName(EscapedPath.bare(declaration.name))]
        }
        nested = Dictionary(grouping: names.filter { $0.parent != nil }) { name in
            resolved.path(of: name.parent ?? "", in: name.file)
        }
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

    /// What caps the members of the type that `node`, an extension in
    /// `file`, extends; nil when the module declares no such type.
    func memberCap(ofExtendedBy node: ExtensionDeclSyntax, in file: String) -> AccessLevel? {
        memberCap(of: paths.path(of: ExtendedTypePaths.written(node.extendedType), in: file), in: file)
    }

    /// The names the `where` clause of `node`, an extension in `file`, can
    /// use alone: the extended type's own and the parameters of the types
    /// around it; nil when neither the module, as far as `file` sees it, nor
    /// the standard library's list has the type.
    func names(ofExtendedBy node: ExtensionDeclSyntax, in file: String) -> ExtendedTypeNames? {
        names(
            at: paths.path(of: ExtendedTypePaths.written(node.extendedType), in: file),
            in: file,
            under: BuildConditions(around: Syntax(node))
        )
    }

    /// What `file` nests as `private` or `fileprivate` in the type that
    /// `node`, an extension in it, extends, however either is spelled, where
    /// both can be compiled together.
    func privateNames(ofExtendedBy node: ExtensionDeclSyntax, in file: String) -> [NamedType] {
        let path = paths.path(of: ExtendedTypePaths.written(node.extendedType), in: file)
        return (nested[path] ?? []).filter { $0.file == file && $0.isShared == false }
            .filter { $0.conditions.contradict(BuildConditions(around: Syntax(node))) == false }
    }

    /// The names an extension in `file`, compiled under `conditions`, of the
    /// type at `path` can use alone.
    private func names(
        at path: [SpelledName],
        in file: String,
        under conditions: BuildConditions
    ) -> ExtendedTypeNames? {
        let seen = declarations(at: path, in: file)
        let standard = ExtendedTypeNames.standard(path.map(\.text).joined(separator: "."))
        guard var known = seen.isEmpty ? standard : ExtendedTypeNames() else {
            return nil
        }
        for declaration in seen {
            known.formUnion(declaration.names)
        }
        for name in nestedNames(at: path, in: file) where name.conditions.contradict(conditions) == false {
            known.insert(name.name)
        }
        if path.count > 1, seen.isEmpty == false,
           let outer = names(at: path.dropLast(), in: file, under: conditions) {
            known.addParameters(of: outer)
        }
        return known
    }

    /// The names nested in the type at `path` that `file` sees: all of its
    /// own, and what each other file shares, unless that file nests it in a
    /// private type of its own at that path. (When `file` has such a type,
    /// that already caps the members of its extensions.)
    private func nestedNames(at path: [SpelledName], in file: String) -> [NamedType] {
        (nested[path] ?? []).filter { name in
            name.file == file || (name.isShared && hasOwnType(at: path, in: name.file) == false)
        }
    }

    /// Whether the type at `path`, as `file` means it, is one that no other
    /// file sees.
    private func hasOwnType(at path: [SpelledName], in file: String) -> Bool {
        declarations(at: path, in: file).contains { memberCap(of: $0) <= .fileprivate }
    }

    /// The declarations of the type at `path` that `file` means: its own,
    /// else those of other files, whose file-scoped types it doesn't see.
    private func declarations(at path: [SpelledName], in file: String) -> [Declaration] {
        let found = declarations[path] ?? []
        let local = found.filter { $0.file == file }
        return local.isEmpty ? found.filter { memberCap(of: $0) > .fileprivate } : local
    }

    /// What caps the members of the type at `path`, as `file` means it.
    private func memberCap(of path: [SpelledName], in file: String) -> AccessLevel? {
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
            let cap = memberCap(of: paths.path(of: parent, in: declaration.file), in: declaration.file) ?? .open
            scope = AccessScope(defaultLevel: .internal, defaultIsWritten: false, cap: cap)

        case let .extended(type, written):
            scope = AccessScope.file.members(
                ofExtensionWritten: written,
                typeCap: memberCap(of: paths.path(of: type, in: declaration.file), in: declaration.file)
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
