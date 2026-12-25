//
//  ClosureCallers.swift
//  SwiftStatsCore
//
//  The types of a module with an initialiser taking a closure it can't keep
//  (PRD §7.8, issue 65): one not `@escaping`, which it can only call. A type
//  is known by its path, whichever file and extension the initialiser is
//  in, and a parameter's type may be one of the module's typealiases of a
//  function type. The parameters' labels tell which arguments may be called.
//  An `@autoclosure` parameter is left out: a closure written for it is what
//  its expression gives, which the initialiser may keep.
//

import SwiftSyntax

/// The initialisers that may call a closure passed to them, by their types.
struct ClosureCallers {
    /// Finds a file's initialisers and typealiases.
    private final class Finder: SyntaxVisitor {
        /// The parameters of each initialiser, with the path of the type it
        /// is in. One taking any number of closures (`...`) keeps them if
        /// it likes, and is left out.
        private(set) var initializers: [(owner: [String], parameters: [FunctionParameterSyntax])] = []
        /// The paths of the typealiases of a function type.
        private(set) var aliases: Set<[String]> = []
        /// The module's name.
        private let module: String

        /// Creates a finder for a file of `module`.
        init(module: String) {
            self.module = module
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            initializers.append((
                ClosureCallers.typePath(around: Syntax(node), in: module),
                node.signature.parameterClause.parameters.filter { $0.ellipsis == nil }
            ))
            return .skipChildren
        }

        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            if ClosureCallers.isNonEscaping(node.initializer.value) {
                let owner = ClosureCallers.typePath(around: Syntax(node), in: module)
                aliases.insert(ClosureCallers.path(owner + [CallSignature.name(of: node.name)], in: module))
            }
            return .skipChildren
        }

        /// Whether `type`, written in the type at `path`, names one of
        /// `aliases` without marking it `@escaping`: the type's own, one of
        /// a type around it or the module's.
        func names(_ type: TypeSyntax, in path: [String]) -> Bool {
            if let attributed = type.as(AttributedTypeSyntax.self) {
                return ClosureCallers.canBeKept(attributed) == false && names(attributed.baseType, in: path)
            }
            guard type.is(IdentifierTypeSyntax.self) || type.is(MemberTypeSyntax.self) else {
                return false
            }
            let written = CallReferenceBuilder.path(of: type)
            return (0...path.count).contains { count in
                aliases.contains(ClosureCallers.path(path.prefix(count) + written, in: module))
            }
        }

        deinit {
            // Nothing to release: the finder holds only value types.
        }
    }

    /// The labels of the parameters taking such a closure, nil for one
    /// without, by the path of the initialisers' type.
    private let labels: [[String]: Set<String?>]

    /// The initialisers in `files`, the files of the target `module`.
    init(files: [ParsedFile], module: String) {
        let finder = Finder(module: C99Identifier.moduleName(of: module))
        for file in files {
            finder.walk(file.tree)
        }
        labels = finder.initializers.reduce(into: [:]) { found, initializer in
            let (owner, parameters) = initializer
            for parameter in parameters
            where Self.isNonEscaping(parameter.type) || finder.names(parameter.type, in: owner) {
                found[owner, default: []].insert(Self.label(parameter.firstName))
            }
        }
    }

    /// Whether `type` is a function's, neither optional nor marked
    /// `@escaping` or `@autoclosure`.
    private static func isNonEscaping(_ type: TypeSyntax) -> Bool {
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return isNonEscaping(only.type)
        }
        guard let attributed = type.as(AttributedTypeSyntax.self) else {
            return type.is(FunctionTypeSyntax.self)
        }
        return canBeKept(attributed) == false && isNonEscaping(attributed.baseType)
    }

    /// Whether a closure written for a parameter of `type` can be kept: it
    /// is marked `@escaping`, or `@autoclosure`, whose value can be.
    private static func canBeKept(_ type: AttributedTypeSyntax) -> Bool {
        type.attributes.contains { attribute in
            let name = attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription
            return name == "escaping" || name == "autoclosure"
        }
    }

    /// The label `token` gives a parameter or an argument; nil for none.
    private static func label(_ token: TokenSyntax?) -> String? {
        token.flatMap { $0.tokenKind == .wildcard ? nil : CallSignature.name(of: $0) }
    }

    /// `path` without the name of `module` before a type's or typealias's.
    private static func path(_ path: [String], in module: String) -> [String] {
        path.count > 1 && path.first == module ? Array(path.dropFirst()) : path
    }

    /// The path of the type or extension around `node`, without the name of
    /// `module`, the module it is in; empty outside any.
    static func typePath(around node: Syntax, in module: String) -> [String] {
        var path: [String] = []
        var current = node.parent
        while let ancestor = current {
            if let extended = ancestor.as(ExtensionDeclSyntax.self)?.extendedType {
                path = CallReferenceBuilder.path(of: extended) + path
            } else if ancestor.isProtocol(DeclGroupSyntax.self),
                      let name = ancestor.asProtocol(NamedDeclSyntax.self)?.name {
                path.insert(CallSignature.name(of: name), at: 0)
            }
            current = ancestor.parent
        }
        return Self.path(path, in: module)
    }

    /// Whether an initialiser of the type at `path` may call a closure
    /// passed as the argument labelled `label`, nil or `_` for none.
    func mayCall(argumentLabelled label: TokenSyntax?, ofTypeAt path: [String]) -> Bool {
        labels[path]?.contains(Self.label(label)) == true
    }

    /// Whether an initialiser of the type at `path` may call the first
    /// trailing closure of a call, which could be for any label.
    func mayCallTrailing(ofTypeAt path: [String]) -> Bool {
        labels[path] != nil
    }
}
