//
//  TypeDeclarationVisitor.swift
//  coupling-probe
//
//  Lists a file's type declarations with their lexical path and file-scope
//  facts. Every `#if` clause is walked (design D7: the union of clauses).
//  A declaration inside a code block, an accessor block, a switch case or
//  a closure is local.
//

import SwiftSyntax

/// Collects `TypeDeclarationOutput`s from one tree.
final class TypeDeclarationVisitor: SyntaxVisitor {
    /// The access modifiers a declaration can write.
    private static let accessLevels: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]
    /// The two that scope a declaration to its file.
    private static let fileScopes: Set<String> = ["private", "fileprivate"]

    /// The declarations found, in source order.
    private(set) var declarations: [TypeDeclarationOutput] = []
    /// Lines and columns in the tree.
    private let converter: SourceLocationConverter
    /// The enclosing types and extensions, outermost first.
    private var enclosing: [TypePathComponent] = []
    /// How many bodies enclose the current node.
    private var bodyDepth = 0

    /// A visitor over `tree`, named `path` in its locations.
    init(tree: SourceFileSyntax, path: String) {
        converter = SourceLocationConverter(fileName: path, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    /// The access level `modifiers` write, ignoring setter-only forms such as `private(set)`.
    private static func access(of modifiers: DeclModifierListSyntax) -> String? {
        modifiers.first { $0.detail == nil && accessLevels.contains($0.name.text) }?.name.text
    }

    /// A name without the backticks that only escape it.
    private static func unescaped(_ name: TokenSyntax) -> String {
        let text = name.text
        guard text.count > 1, text.hasPrefix("`"), text.hasSuffix("`") else {
            return text
        }
        return String(text.dropFirst().dropLast())
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(kind: "struct", name: node.name, modifiers: node.modifiers, node: Syntax(node))
    }

    override func visitPost(_: StructDeclSyntax) {
        leave()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(kind: "class", name: node.name, modifiers: node.modifiers, node: Syntax(node))
    }

    override func visitPost(_: ClassDeclSyntax) {
        leave()
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(kind: "enum", name: node.name, modifiers: node.modifiers, node: Syntax(node))
    }

    override func visitPost(_: EnumDeclSyntax) {
        leave()
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(kind: "protocol", name: node.name, modifiers: node.modifiers, node: Syntax(node))
    }

    override func visitPost(_: ProtocolDeclSyntax) {
        leave()
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enter(kind: "actor", name: node.name, modifiers: node.modifiers, node: Syntax(node))
    }

    override func visitPost(_: ActorDeclSyntax) {
        leave()
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        enclosing.append(TypePathComponent(
            kind: "extension",
            name: node.extendedType.trimmedDescription,
            access: Self.access(of: node.modifiers)
        ))
        return .visitChildren
    }

    override func visitPost(_: ExtensionDeclSyntax) {
        leave()
    }

    override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: CodeBlockSyntax) {
        bodyDepth -= 1
    }

    override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: AccessorBlockSyntax) {
        bodyDepth -= 1
    }

    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: ClosureExprSyntax) {
        bodyDepth -= 1
    }

    override func visit(_: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        bodyDepth += 1
        return .visitChildren
    }

    override func visitPost(_: SwitchCaseSyntax) {
        bodyDepth -= 1
    }

    /// Records a type declaration and makes it the innermost enclosing one.
    private func enter(
        kind: String,
        name: TokenSyntax,
        modifiers: DeclModifierListSyntax,
        node: Syntax
    ) -> SyntaxVisitorContinueKind {
        let access = Self.access(of: modifiers)
        let component = TypePathComponent(kind: kind, name: Self.unescaped(name), access: access)
        let enclosedByFileScope = enclosing.contains { $0.access.map(Self.fileScopes.contains) ?? false }
        let ownFileScope = access.map(Self.fileScopes.contains) ?? false
        let location = converter.location(for: node.positionAfterSkippingLeadingTrivia)
        let components = enclosing + [component]
        declarations.append(TypeDeclarationOutput(
            kind: kind,
            components: components,
            path: components.map(\.name).joined(separator: "."),
            line: location.line,
            column: location.column,
            access: access,
            enclosedByFileScope: enclosedByFileScope,
            isLocal: bodyDepth > 0,
            fileScoped: bodyDepth == 0 && (ownFileScope || enclosedByFileScope)
        ))
        enclosing.append(component)
        return .visitChildren
    }

    /// Leaves the innermost type or extension.
    private func leave() {
        enclosing.removeLast()
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
