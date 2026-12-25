//
//  DeclarationFinder.swift
//  SwiftStatsCore
//
//  Finds what `PackageScopes` and `ClosureCallers` need of a file: its
//  types, typealiases, associated types and initialisers, wherever they are
//  declared, and the modules it imports.
//

import SwiftSyntax

/// Finds the declarations of one file.
final class DeclarationFinder: SyntaxVisitor {
    /// The structs, classes, enums, actors and protocols.
    private(set) var types: [Syntax] = []
    /// The typealiases.
    private(set) var aliases: [TypeAliasDeclSyntax] = []
    /// The associated types.
    private(set) var associatedTypes: [AssociatedTypeDeclSyntax] = []
    /// The initialisers.
    private(set) var initializers: [InitializerDeclSyntax] = []
    /// The modules it imports.
    private var imports: Set<String> = []
    /// Those it imports whole.
    private var whole: Set<String> = []
    /// Those it imports a single declaration of, by its name.
    private var single: [String: Set<String>] = [:]
    /// Those it imports as `@testable`.
    private var testable: Set<String> = []
    /// The file.
    private let parsed: ParsedFile
    /// Its module's name.
    private let module: String

    /// The file and what it imports.
    private(set) lazy var file = ScopedFile(
        module: module,
        path: parsed.path,
        imports: imports,
        whole: whole,
        single: single,
        testable: testable,
        exports: ExportedImports.modules(in: parsed.tree)
    )

    /// Finds the declarations of `parsed`, a file of the target `target`.
    init(_ parsed: ParsedFile, target: String) {
        self.parsed = parsed
        module = C99Identifier.moduleName(of: target)
        super.init(viewMode: .sourceAccurate)
        walk(parsed.tree)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        types.append(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        types.append(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        types.append(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        types.append(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        types.append(Syntax(node))
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        aliases.append(node)
        return .skipChildren
    }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        associatedTypes.append(node)
        return .skipChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        initializers.append(node)
        return .visitChildren
    }

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.path.first?.name {
            let imported = CallSignature.name(of: name)
            imports.insert(imported)
            if node.importKindSpecifier != nil, let last = node.path.last?.name {
                single[CallSignature.name(of: last), default: []].insert(imported)
            } else {
                whole.insert(imported)
            }
            let isTestable = node.attributes.contains { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "testable"
            }
            if isTestable {
                testable.insert(imported)
            }
        }
        return .skipChildren
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
