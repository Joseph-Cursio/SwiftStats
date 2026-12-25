//
//  FileScopedTypes.swift
//  SwiftStatsCore
//
//  Finds the types a file declares `private` or `fileprivate`, directly or
//  by nesting inside one. An extension of such a type, even one written
//  without a modifier, can only be seen in this file, so its members' keys
//  need the file too: two files may each declare their own `private struct
//  Book` and extend it identically. The names an extension can use for
//  something private, typealiases included, are found along the way
//  (`FileScopedNames`).
//

import SwiftSyntax

/// Collects the dotted paths of file-scoped types in one file.
final class FileScopedTypes: SyntaxVisitor {
    /// A type or extension the visitor is in.
    private struct Enclosing {
        /// The name as a dotted path spells it.
        let name: String
        /// Its names without backticks and generic arguments.
        let path: [String]
        /// Whether what it declares is file-scoped.
        let isFileScoped: Bool
        /// Whether it is an extension.
        var isExtension = false
    }

    /// Paths of file-scoped types, such as `Book` or `Outer.Inner`.
    private var paths: FileScopedPaths = []
    /// The names of file-scoped types and typealiases.
    private var names: FileScopedNames
    /// The enclosing types and extensions, outermost first.
    private var stack: [Enclosing] = []

    /// Creates a visitor of a file of `module`.
    init(module: String?) {
        names = FileScopedNames(module: module)
        super.init(viewMode: .sourceAccurate)
    }

    /// The dotted paths of file-scoped types declared in `tree`.
    static func paths(in tree: SourceFileSyntax) -> FileScopedPaths {
        let visitor = Self(module: nil)
        visitor.walk(tree)
        return visitor.paths
    }

    /// The names of what `tree`, a file of `module`, declares file-scoped.
    static func names(in tree: SourceFileSyntax, module: String) -> FileScopedNames {
        let visitor = Self(module: module)
        visitor.walk(tree)
        return visitor.names
    }

    /// Whether an extension of `extendedType` (as written) extends a
    /// file-scoped type: the type itself or any type it is nested in. A
    /// raw identifier's dots don't split it (`EscapedPath`). Paths compare
    /// by their bytes, as Swift compares names.
    static func isFileScoped(_ extendedType: String, in paths: FileScopedPaths) -> Bool {
        var prefix = ""
        for component in EscapedPath.components(of: extendedType) {
            prefix = prefix.isEmpty ? component : prefix + "." + component
            if paths.contains(prefix) {
                return true
            }
        }
        return false
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text, node.modifiers)
        return .visitChildren
    }

    override func visitPost(_: StructDeclSyntax) {
        stack.removeLast()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text, node.modifiers)
        return .visitChildren
    }

    override func visitPost(_: ClassDeclSyntax) {
        stack.removeLast()
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text, node.modifiers)
        return .visitChildren
    }

    override func visitPost(_: EnumDeclSyntax) {
        stack.removeLast()
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text, node.modifiers)
        return .visitChildren
    }

    override func visitPost(_: ActorDeclSyntax) {
        stack.removeLast()
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text, node.modifiers)
        return .visitChildren
    }

    override func visitPost(_: ProtocolDeclSyntax) {
        stack.removeLast()
    }

    /// An extension's nested types live under the extended type's path. A
    /// `private extension` makes them file-scoped, but not the extended type.
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let extended = CanonicalText.render(node.extendedType)
        let path = names.path(of: node.extendedType)
        stack.append(Enclosing(
            name: extended,
            path: path.isEmpty ? [extended] : path,
            isFileScoped: FunctionCollector.isFileScoped(node.modifiers),
            isExtension: true
        ))
        return .visitChildren
    }

    override func visitPost(_: ExtensionDeclSyntax) {
        stack.removeLast()
    }

    /// A typealias is a name, not a type of its own, so it has no path.
    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        if FunctionCollector.isFileScoped(node.modifiers) || stack.last?.isFileScoped == true {
            insertName(stack.flatMap(\.path) + [EscapedPath.bare(node.name.text)], isType: false)
        }
        return .skipChildren
    }

    /// A type in a body, an accessor or a closure is local: its name starts
    /// a path of its own (`TypeCollector`), so it is none of the enclosing
    /// type's nested types, and doesn't make a nested type of its name
    /// file-scoped. A short getter's body (`var made: Int { … }`) and a
    /// closure's aren't code blocks.
    override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    /// Records the name at `path`, from the outermost enclosing type on,
    /// a type's or a typealias's.
    private func insertName(_ path: [String], isType: Bool) {
        names.insert(path, isType: isType, isInExtension: stack.first?.isExtension == true)
    }

    /// Records a type and opens its scope.
    private func push(_ name: String, _ modifiers: DeclModifierListSyntax) {
        let isFileScoped = FunctionCollector.isFileScoped(modifiers) || stack.last?.isFileScoped == true
        stack.append(Enclosing(name: name, path: [EscapedPath.bare(name)], isFileScoped: isFileScoped))
        if isFileScoped {
            insertName(stack.flatMap(\.path), isType: true)
            paths.insert(stack.map(\.name).joined(separator: "."))
        }
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
