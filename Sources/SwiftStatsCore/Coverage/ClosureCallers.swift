//
//  ClosureCallers.swift
//  SwiftStatsCore
//
//  The initialisers of the package that take a closure they can't keep (PRD
//  §7.8, issue 65): one not `@escaping`, which they can only call. They are
//  looked for by type, whichever file and extension they are in, among those
//  the type has and those it inherits from a superclass the package declares,
//  but for those with the labels of one of its own. A parameter's type may be a typealias
//  of a function type, or of another such typealias, in any file and in the
//  package's modules its file imports (`PackageScopes`). The parameters'
//  labels tell which arguments may be called. An `@autoclosure` parameter is
//  left out: a closure written for it is what its expression gives, which the
//  initialiser may keep.
//

import SwiftSyntax

/// The initialisers that may call a closure passed to them, by their types.
struct ClosureCallers {
    /// An initialiser.
    private struct Initializer {
        /// Its declaration.
        let node: InitializerDeclSyntax
        /// Where it can be used.
        let visibility: DeclarationVisibility

        /// Whether it is written `convenience`.
        var isConvenience: Bool {
            has(.convenience)
        }

        /// Whether it overrides a superclass's, as far as it says: one that
        /// is `required` there needs no `override`.
        var isOverriding: Bool {
            has(.override) || has(.required)
        }

        /// Whether it is in an `#if`, so there may be no such initialiser.
        var isConditional: Bool {
            node.parent?.parent?.parent?.is(IfConfigClauseSyntax.self) == true
        }

        /// Whether it is a class's designated one, and surely there.
        var isDesignated: Bool {
            isConvenience == false && isConditional == false
        }

        /// Its parameters' labels, nil for one without.
        var labels: [String?] {
            node.signature.parameterClause.parameters.map { ClosureCallers.label($0.firstName) }
        }

        /// Whether it is written `keyword`.
        private func has(_ keyword: Keyword) -> Bool {
            node.modifiers.contains { $0.name.tokenKind == .keyword(keyword) }
        }
    }

    /// The package's types and typealiases.
    private let scopes: PackageScopes
    /// The initialisers each type or extension of it declares.
    private let initializers: [DeclarationScope: [Initializer]]
    /// The files, by path.
    private let files: [String: ScopedFile]

    /// The initialisers in `files`, the package's, each with its target.
    init(files: [(module: String, file: ParsedFile)]) {
        let finders = files.map { DeclarationFinder($0.file, target: $0.module) }
        let found = PackageScopes(finders)
        scopes = found
        self.files = Dictionary(finders.map { ($0.file.path, $0.file) }) { first, _ in first }
        initializers = finders.reduce(into: [:]) { result, finder in
            for node in finder.initializers {
                let visibility = DeclarationVisibility(of: Syntax(node), in: finder.file)
                if let type = found.type(around: Syntax(node), in: finder.file) {
                    result[type, default: []].append(Initializer(node: node, visibility: visibility))
                }
            }
        }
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
        return path.count > 1 && path.first == module ? Array(path.dropFirst()) : path
    }

    /// Whether the type written `type` at `site` is a function's, neither
    /// optional nor marked `@escaping` or `@autoclosure`, read through the
    /// typealiases it names, after those `followed`. A name that several
    /// imported modules declare means that of one, so it must be such a type
    /// in each; one declared twice in a module is in the branches of an
    /// `#if`, and needs to be in one.
    private func isNonEscaping(
        _ type: TypeSyntax,
        at site: PackageScopes.Site,
        following followed: Set<SyntaxIdentifier> = []
    ) -> Bool {
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return isNonEscaping(only.type, at: site, following: followed)
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return Self.canBeKept(attributed) == false
                && isNonEscaping(attributed.baseType, at: site, following: followed)
        }
        guard type.is(IdentifierTypeSyntax.self) || type.is(MemberTypeSyntax.self) else {
            return type.is(FunctionTypeSyntax.self)
        }
        let found = scopes.meanings(of: PackageScopes.path(of: type), at: site)
        let byModule = Dictionary(grouping: found) { $0.visibility.file.module }.values
        return byModule.isEmpty == false && byModule.allSatisfy { declared in
            declared.contains { one in
                guard case .alias(let alias) = one.meaning, followed.contains(alias.id) == false else {
                    return false
                }
                return isNonEscaping(
                    alias.initializer.value,
                    at: PackageScopes.Site(node: Syntax(alias), file: one.visibility.file),
                    following: followed.union([alias.id])
                )
            }
        }
    }

    /// The initialisers that `file` can call to build the type `scope`: its
    /// own, and those it inherits, but for any with the labels of its own,
    /// which may be the same one declared again. A class inherits its
    /// superclass's when it declares no designated one, not even in an `#if`,
    /// and the convenience ones when it overrides every designated one, but
    /// not where its module can't see each of those; `seen` are its
    /// subclasses.
    private func initializers(
        building scope: DeclarationScope,
        from file: ScopedFile,
        seen: Set<DeclarationScope> = []
    ) -> [Initializer] {
        let declared = initializers[scope] ?? []
        let own = declared.filter { scopes.canUse($0.visibility, from: file) }
        guard seen.contains(scope) == false, let superclass = scopes.superclass(of: scope) else {
            return own
        }
        let designated = designated(of: superclass)
        let isWhole = designated.allSatisfy { one in
            one.visibility.file.module == scope.module || one.visibility.level >= .public
        }
        let inherited = initializers(building: superclass, from: file, seen: seen.union([scope]))
            .filter { one in
                (isWhole || one.isConvenience == false) && declared.contains { $0.labels == one.labels } == false
            }
        guard declared.contains(where: { $0.isConvenience == false }) else {
            return own + inherited
        }
        return overridesAll(designated, among: declared) ? own + inherited.filter(\.isConvenience) : own
    }

    /// Whether `declared`, a class's initialisers, override each of its
    /// superclass's `designated` ones. As many must override one with the
    /// same labels as there are. A superclass with none has one without
    /// parameters.
    private func overridesAll(_ designated: [Initializer], among declared: [Initializer]) -> Bool {
        let overriding = declared.filter(\.isOverriding).reduce(into: [:]) { $0[$1.labels, default: 0] += 1 }
        return (designated.isEmpty ? [[]] : designated.map(\.labels))
            .reduce(into: [:]) { $0[$1, default: 0] += 1 }
            .allSatisfy { labels, count in (overriding[labels] ?? 0) >= count }
    }

    /// The designated initialisers of the class `scope`, those it inherits
    /// when it declares none; `seen` are its subclasses.
    private func designated(of scope: DeclarationScope, seen: Set<DeclarationScope> = []) -> [Initializer] {
        let own = (initializers[scope] ?? []).filter(\.isDesignated)
        guard own.isEmpty, seen.contains(scope) == false else {
            return own
        }
        return scopes.superclass(of: scope).map { designated(of: $0, seen: seen.union([scope])) } ?? []
    }

    /// The labels, nil for none, of the closures that initialisers of the
    /// type around `call`, in the file at `path`, may call. A parameter
    /// taking any number of closures (`...`) keeps them if it likes.
    private func calledLabels(around call: Syntax, in path: String) -> Set<String?> {
        guard let file = files[path], let type = scopes.type(around: call, in: file) else {
            return []
        }
        return initializers(building: type, from: file).reduce(into: []) { labels, initializer in
            for parameter in initializer.node.signature.parameterClause.parameters where parameter.ellipsis == nil {
                let site = PackageScopes.Site(node: Syntax(parameter), file: initializer.visibility.file)
                if isNonEscaping(parameter.type, at: site) {
                    labels.insert(Self.label(parameter.firstName))
                }
            }
        }
    }

    /// Whether an initialiser of the type around `call`, in the file at
    /// `path`, may call a closure passed as the argument labelled `label`,
    /// nil or `_` for none.
    func mayCall(argumentLabelled label: TokenSyntax?, of call: Syntax, in path: String) -> Bool {
        calledLabels(around: call, in: path).contains(Self.label(label))
    }

    /// Whether an initialiser of the type around `call`, in the file at
    /// `path`, may call its first trailing closure, which could be for any
    /// label.
    func mayCallTrailing(of call: Syntax, in path: String) -> Bool {
        calledLabels(around: call, in: path).isEmpty == false
    }
}
