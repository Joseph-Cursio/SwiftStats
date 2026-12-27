//
//  PackageScopes.swift
//  SwiftStatsCore
//
//  What a type's name written somewhere in the package means there (PRD
//  §7.8, issue 65): looked for as Swift does, from the innermost
//  declaration around it outwards, then in its file, its module and the
//  package's modules its file imports. The nearest scope declaring the name
//  hides it further out, whatever it declares, and a class's scope holds
//  what its superclasses declare. What is declared twice in one scope, as
//  in the branches of an `#if`, is found twice. Names that other packages
//  or a protocol declare aren't found.
//

import SwiftSyntax

/// The package's types and typealiases, by where they are declared.
struct PackageScopes {
    /// What names are followed through, so that ones naming each other end.
    private typealias Followed = Set<SyntaxIdentifier>

    /// A place in the package's code.
    struct Site {
        /// The code.
        let node: Syntax
        /// The file it is in.
        let file: ScopedFile
    }

    /// What a declared name is.
    enum Meaning {
        /// A typealias, declared at the site.
        case alias(TypeAliasDeclSyntax)
        /// Any other type a value can have, such as a generic parameter.
        case other
        /// A type, by the scope its members are in.
        case type(DeclarationScope)
    }

    /// A name a scope declares.
    struct Declared {
        /// What it is.
        let meaning: Meaning
        /// Where it can be used.
        let visibility: DeclarationVisibility
    }

    /// How code in a type names that type.
    private static let own = "Self"

    /// The names each scope declares.
    private(set) var declared: [DeclarationScope: [String: [Declared]]] = [:]
    /// What each class inherits from, as written: at most one is a class.
    private var inherited: [DeclarationScope: [(type: TypeSyntax, site: Site)]] = [:]
    /// The classes.
    private var classes: Set<DeclarationScope> = []
    /// The modules each module's files re-export.
    let exports: [String: Set<String>]
    /// The modules each module's files import.
    let imports: [String: Set<String>]

    /// The scopes of `files`, which `finders` have walked.
    init(_ finders: [DeclarationFinder]) {
        exports = finders.reduce(into: [:]) { found, finder in
            found[finder.file.module, default: []].formUnion(finder.file.exports)
        }
        imports = finders.reduce(into: [:]) { found, finder in
            found[finder.file.module, default: []].formUnion(finder.file.imports)
        }
        // An extension may be of a type whose name any file declares, so
        // the names outside every type and extension come first.
        for isNested in [false, true] {
            for finder in finders {
                declare(finder, nested: isNested)
            }
        }
    }

    /// The names `type` is written with, `Self` too; none when it isn't
    /// plainly a name.
    static func path(of type: TypeSyntax) -> [String] {
        if let member = type.as(MemberTypeSyntax.self) {
            let base = path(of: member.baseType)
            return base.isEmpty ? [] : base + [CallSignature.name(of: member.name)]
        }
        let isOwn = type.as(IdentifierTypeSyntax.self)?.name.tokenKind == .keyword(.Self)
        return isOwn ? [own] : CallReferenceBuilder.path(of: type)
    }

    /// The paths of the types that `type` names: of each in `Base & Other`,
    /// which a class can inherit from, by a typealias too.
    private static func paths(of type: TypeSyntax) -> [[String]] {
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return paths(of: attributed.baseType)
        }
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.flatMap { paths(of: $0.type) }
        }
        return [path(of: type)]
    }

    /// Adds what `finder` found inside a type or extension, or outside any.
    private mutating func declare(_ finder: DeclarationFinder, nested isNested: Bool) {
        for alias in finder.aliases where DeclarationScope.isNested(Syntax(alias)) == isNested {
            declare(alias.name, as: .alias(alias), at: Site(node: Syntax(alias), file: finder.file))
        }
        for name in finder.associatedTypes where isNested {
            declare(name.name, as: .other, at: Site(node: Syntax(name), file: finder.file))
        }
        for type in finder.types where DeclarationScope.isNested(type) == isNested {
            guard let name = type.asProtocol(NamedDeclSyntax.self)?.name else {
                continue
            }
            let site = Site(node: type, file: finder.file)
            let scope = self.scope(of: site)
            declare(name, as: .type(scope), at: site)
            for parameter in type.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause?.parameters
                ?? [] {
                let generic = Declared(meaning: .other, visibility: .init(file: finder.file, level: .public))
                declared[scope, default: [:]][CallSignature.name(of: parameter.name), default: []].append(generic)
            }
            if let declaration = type.as(ClassDeclSyntax.self) {
                classes.insert(scope)
                let types = declaration.inheritanceClause?.inheritedTypes.map { ($0.type, site) }
                inherited[scope, default: []] += types ?? []
            }
        }
    }

    /// Adds `name`, declared at `site` as `meaning`.
    private mutating func declare(_ name: TokenSyntax, as meaning: Meaning, at site: Site) {
        let found = Declared(meaning: meaning, visibility: DeclarationVisibility(of: site.node, in: site.file))
        declared[holder(of: site), default: [:]][CallSignature.name(of: name), default: []].append(found)
    }

    /// The scope the declaration at `site` is in.
    private func holder(of site: Site) -> DeclarationScope {
        var current = site.node.parent
        while let node = current {
            if node.isProtocol(DeclGroupSyntax.self) {
                return scope(of: Site(node: node, file: site.file))
            }
            if let local = DeclarationScope(block: node, in: site.file) {
                return local
            }
            current = node.parent
        }
        let isFilePrivate = DeclarationVisibility(of: site.node, in: site.file).isFilePrivate
        return isFilePrivate ? DeclarationScope(file: site.file) : DeclarationScope(module: site.file.module, path: [])
    }

    /// The scope of the innermost type or extension around `node`, in
    /// `file`; nil outside any.
    func type(around node: Syntax, in file: ScopedFile) -> DeclarationScope? {
        var current = node.parent
        while let ancestor = current {
            if ancestor.isProtocol(DeclGroupSyntax.self) {
                return scope(of: Site(node: ancestor, file: file))
            }
            current = ancestor.parent
        }
        return nil
    }

    /// The scope of the members of the type or extension at `site`.
    private func scope(of site: Site) -> DeclarationScope {
        if let extended = site.node.as(ExtensionDeclSyntax.self)?.extendedType {
            return scope(extendedAs: CallReferenceBuilder.path(of: extended), in: site.file, following: [])
        }
        let name = site.node.asProtocol(NamedDeclSyntax.self).map { [CallSignature.name(of: $0.name)] } ?? []
        return holder(of: site).adding(name)
    }

    /// The scope of the members of the type an extension in `file` names by
    /// `path`. One the package doesn't declare is in no module.
    private func scope(
        extendedAs path: [String],
        in file: ScopedFile,
        following followed: Followed
    ) -> DeclarationScope {
        guard let first = path.first else {
            return DeclarationScope(module: "", path: [])
        }
        let (found, rest) = topLevel(path: path, from: file)
        for one in found {
            switch one.meaning {
            case .type(let scope):
                return scope.adding(rest)

            case .alias(let alias) where followed.contains(alias.id) == false:
                let value = CallReferenceBuilder.path(of: alias.initializer.value)
                return scope(extendedAs: value, in: one.visibility.file, following: followed.union([alias.id]))
                    .adding(rest)

            default:
                continue
            }
        }
        let isQualified = path.count > 1 && (first == file.module || file.imports.contains(first))
        return DeclarationScope(module: "", path: isQualified ? Array(path.dropFirst()) : path)
    }

    /// What the type written as `path` at `site` is declared as.
    func meanings(of path: [String], at site: Site) -> [Declared] {
        meanings(of: path, at: site, following: [])
    }

    /// `meanings(of:at:)`, after the declarations `followed`.
    private func meanings(of path: [String], at site: Site, following followed: Followed) -> [Declared] {
        guard let first = path.first else {
            return []
        }
        var (found, rest) = (enclosing(first, at: site, following: followed), Array(path.dropFirst()))
        if first == Self.own, let type = type(around: site.node, in: site.file) {
            found = [Declared(meaning: .type(type), visibility: .init(file: site.file, level: .public))]
        }
        if found.isEmpty {
            (found, rest) = topLevel(path: path, from: site.file)
        }
        if found.isEmpty, let last = path.last, path.count > 1 {
            // An extension may declare it, of a type from another package.
            let type = scope(extendedAs: path.dropLast(), in: site.file, following: [])
            return member(last, of: type, from: site.file, following: followed)
        }
        for name in rest {
            found = found.flatMap { types(of: $0, following: followed) }.flatMap { type in
                member(name, of: type, from: site.file, following: followed)
            }
        }
        return found
    }

    /// What the declarations around `site` say `name` is, innermost first.
    private func enclosing(_ name: String, at site: Site, following followed: Followed) -> [Declared] {
        var current: Syntax? = site.node
        while let node = current {
            let generics = node.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause?.parameters
            if generics?.contains(where: { CallSignature.name(of: $0.name) == name }) == true {
                return [Declared(meaning: .other, visibility: .init(file: site.file, level: .public))]
            }
            var found: [Declared] = []
            if node.isProtocol(DeclGroupSyntax.self) {
                let type = scope(of: Site(node: node, file: site.file))
                found = member(name, of: type, from: site.file, following: followed)
            } else if let block = DeclarationScope(block: node, in: site.file) {
                found = declared[block]?[name] ?? []
            }
            if found.isEmpty == false {
                return found
            }
            current = node.parent
        }
        return []
    }

    /// What the member `name` of the type `scope`, its own or a
    /// superclass's, is to `file`.
    private func member(
        _ name: String,
        of scope: DeclarationScope,
        from file: ScopedFile,
        following followed: Followed
    ) -> [Declared] {
        let found = (declared[scope]?[name] ?? []).filter { canUse($0.visibility, from: file) }
        guard found.isEmpty else {
            return found
        }
        return parent(of: scope, following: followed).map { parent in
            member(name, of: parent.scope, from: file, following: parent.followed)
        } ?? []
    }

    /// The types `found` is or, for a typealias, names.
    private func types(of found: Declared, following followed: Followed) -> [DeclarationScope] {
        switch found.meaning {
        case .type(let scope):
            return [scope]

        case .alias(let alias) where followed.contains(alias.id) == false:
            let site = Site(node: Syntax(alias), file: found.visibility.file)
            let next = followed.union([alias.id])
            return Self.paths(of: alias.initializer.value)
                .flatMap { meanings(of: $0, at: site, following: next) }
                .flatMap { types(of: $0, following: next) }

        default:
            return []
        }
    }

    /// The superclass of the type `scope` that the package declares; nil
    /// for none.
    func superclass(of scope: DeclarationScope) -> DeclarationScope? {
        parent(of: scope, following: [])?.scope
    }

    /// The superclass of the type `scope`, after the declarations
    /// `followed`, and those with the class's.
    private func parent(
        of scope: DeclarationScope,
        following followed: Followed
    ) -> (scope: DeclarationScope, followed: Followed)? {
        for (type, site) in inherited[scope] ?? [] {
            // What a class inherits from is named from outside it.
            guard followed.contains(site.node.id) == false, let outside = site.node.parent else {
                continue
            }
            let next = followed.union([site.node.id])
            for path in Self.paths(of: type) {
                let found = meanings(of: path, at: Site(node: outside, file: site.file), following: next)
                if let named = found.flatMap({ types(of: $0, following: next) }).first(where: classes.contains) {
                    return (named, next)
                }
            }
        }
        return nil
    }
}
