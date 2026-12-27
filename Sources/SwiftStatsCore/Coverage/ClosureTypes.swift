//
//  ClosureTypes.swift
//  SwiftStatsCore
//
//  What a parameter of a written type can do with a closure (PRD §7.8,
//  issues 65 and 146), read through the typealiases of the package it is
//  written by (`PackageScopes`). A name the package doesn't declare may be
//  a typealias of a function type, and a generic parameter or an `Any` may
//  be given a closure too, but seldom are.
//

import SwiftSyntax

/// Reads the types of parameters.
struct ClosureTypes {
    /// The best known types of other packages that no closure is of.
    private static let others: Set<String> = [
        "Array", "Bool", "CGFloat", "CGPoint", "CGRect", "CGSize", "Character", "ClosedRange", "Data", "Date",
        "Decimal", "Dictionary", "Double", "Duration", "Error", "Float", "IndexPath", "Int", "Int16", "Int32",
        "Int64", "Int8", "Never", "Range", "Result", "Selector", "Set", "StaticString", "String", "Substring",
        "TimeInterval", "UInt", "UInt16", "UInt32", "UInt64", "UInt8", "URL", "URLRequest", "UUID", "Void"
    ]
    /// The protocols that closures conform to, and the type of any value.
    private static let ofAll: Set<String> = ["Any", "Copyable", "Escapable", "Sendable", "SendableMetatype"]

    /// The package's types and typealiases.
    let scopes: PackageScopes

    /// Whether `type` is a collection's, a tuple's or a metatype's as
    /// written, or has the name of one of the best known types of other
    /// packages, or is an optional of such a one: no closure is of it.
    static func isPlain(_ type: TypeSyntax) -> Bool {
        switch type.as(TypeSyntaxEnum.self) {
        case .arrayType, .dictionaryType, .inlineArrayType, .metatypeType:
            true

        case .tupleType(let tuple):
            tuple.elements.count == 1 ? tuple.elements.first.map { isPlain($0.type) } == true : true

        case .optionalType(let optional):
            isPlain(optional.wrappedType)

        case .implicitlyUnwrappedOptionalType(let optional):
            isPlain(optional.wrappedType)

        case .attributedType(let attributed):
            isPlain(attributed.baseType)

        case .identifierType, .memberType:
            CallReferenceBuilder.path(of: type).last.map(others.contains) == true

        default:
            false
        }
    }

    /// `type`, whose base type is `base`, with its attributes. An
    /// `@escaping` closure can be kept. Only a function's type has
    /// attributes, whatever it is a typealias of.
    private static func attributed(_ type: AttributedTypeSyntax, base: ClosureType?) -> ClosureType? {
        let names = type.attributes.compactMap { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription
        }
        guard let base, base.isFunction || names.contains("escaping") == false else {
            return names.isEmpty ? nil : ClosureType(use: .kept, inputs: nil)
        }
        return names.contains("escaping") ? base.kept : base
    }

    /// The type `type` is an optional of; nil when it isn't one.
    private static func wrapped(by type: TypeSyntax) -> TypeSyntax? {
        if let optional = type.as(OptionalTypeSyntax.self) {
            return optional.wrappedType
        }
        if let optional = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return optional.wrappedType
        }
        let named = type.as(IdentifierTypeSyntax.self)
        guard named?.name.text == "Optional", case .type(let argument)? = named?.genericArgumentClause?.arguments
            .first?.argument else {
            return nil
        }
        return argument
    }

    /// What the types that each of `modules` gives a name have in common: the
    /// name means that of one, so a closure can only be called when it can in
    /// each.
    private static func common(to modules: [[ClosureType]]) -> ClosureType? {
        // One declared twice in a module is in the branches of an `#if`.
        let found = modules.map { types in
            types.first { $0.use == .called } ?? types.first(where: \.isFunction) ?? types.first
        }
        guard let first = found.lazy.compactMap(\.self).first else {
            return nil
        }
        guard found.contains(where: { $0?.isFunction == true }) else {
            return .unknown
        }
        let isOnly = modules.count == 1 && modules.first?.count == 1
        return ClosureType(
            use: found.allSatisfy { $0?.use == .called } ? .called : .kept,
            inputs: isOnly ? first.inputs : nil
        )
    }

    /// The type of a parameter written `type` in `file`; nil when no closure
    /// can be of it.
    func closure(_ type: TypeSyntax, in file: ScopedFile) -> ClosureType? {
        closure(type, in: file, following: [])
    }

    /// `closure(_:in:)`, after the typealiases `followed`.
    private func closure(
        _ type: TypeSyntax,
        in file: ScopedFile,
        following followed: Set<SyntaxIdentifier>
    ) -> ClosureType? {
        if let function = type.as(FunctionTypeSyntax.self) {
            return ClosureType(use: .called, inputs: inputs(of: function, in: file))
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return closure(only.type, in: file, following: followed)
        }
        if let wrapped = Self.wrapped(by: type) {
            return closure(wrapped, in: file, following: followed)?.kept
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            guard attributed.isAutoclosure else {
                return Self.attributed(attributed, base: closure(attributed.baseType, in: file, following: followed))
            }
            // It takes a closure as the value its expression gives.
            let value = attributed.baseType.as(FunctionTypeSyntax.self)?.returnClause.type
            return value.flatMap { closure($0, in: file, following: followed) }?.kept
        }
        let isAny = type.as(IdentifierTypeSyntax.self)?.name.tokenKind == .keyword(.Any)
        if isAny || type.is(PackExpansionTypeSyntax.self) {
            return .unknown
        }
        if let constrained = type.as(SomeOrAnyTypeSyntax.self) {
            let isOfAll = Self.ofAll.contains(constrained.constraint.trimmedDescription)
            return isOfAll ? .unknown : nil
        }
        let path = PackageScopes.path(of: type)
        guard let name = path.last else {
            return nil
        }
        let found = scopes.meanings(of: path, at: .init(node: Syntax(type), file: file))
        guard found.isEmpty == false else {
            return Self.others.contains(name) ? nil : .unknown
        }
        let byModule = Dictionary(grouping: found) { $0.visibility.file.module }.values
        return Self.common(to: byModule.map { declared in
            declared.compactMap { closure($0, following: followed) }
        })
    }

    /// The type that `found`, the meaning of a name, is, after the
    /// typealiases `followed`; nil when no closure can be of it.
    private func closure(
        _ found: PackageScopes.Declared,
        following followed: Set<SyntaxIdentifier>
    ) -> ClosureType? {
        switch found.meaning {
        case .alias(let alias) where followed.contains(alias.id) == false:
            closure(alias.initializer.value, in: found.visibility.file, following: followed.union([alias.id]))

        case .alias, .type:
            nil

        case .other:
            .unknown
        }
    }

    /// How many inputs a closure of the type `function`, in `file`, has; nil
    /// when not known: it needs none for one that is `Void`, and a parameter
    /// pack stands for any number.
    private func inputs(of function: FunctionTypeSyntax, in file: ScopedFile) -> ClosureInputs? {
        let isUnknown = function.parameters.contains { $0.type.is(PackExpansionTypeSyntax.self) }
            || (function.parameters.count == 1
                && function.parameters.first.map { canBeVoid($0.type, in: file, following: []) } == true)
        return isUnknown ? nil : ClosureInputs(of: function)
    }

    /// Whether `type`, written in `file`, is `Void` or can be, as a generic
    /// parameter or what is a member of one, after the typealiases
    /// `followed`. A name the package doesn't declare is taken for another.
    private func canBeVoid(_ type: TypeSyntax, in file: ScopedFile, following followed: Set<SyntaxIdentifier>) -> Bool {
        if let tuple = type.as(TupleTypeSyntax.self) {
            return tuple.elements.isEmpty || (tuple.elements.count == 1
                && tuple.elements.first.map { canBeVoid($0.type, in: file, following: followed) } == true)
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return canBeVoid(attributed.baseType, in: file, following: followed)
        }
        let path = type.is(OptionalTypeSyntax.self) ? [] : PackageScopes.path(of: type)
        guard let first = path.first, path.last != "Void" else {
            return path.isEmpty == false
        }
        let site = PackageScopes.Site(node: Syntax(type), file: file)
        let found = scopes.meanings(of: path, at: site)
        if found.isEmpty, path.count > 1 {
            return scopes.meanings(of: [first], at: site).contains { one in
                if case .other = one.meaning { true } else { false }
            }
        }
        return found.contains { one in
            switch one.meaning {
            case .alias(let alias):
                followed.contains(alias.id) || canBeVoid(
                    alias.initializer.value,
                    in: one.visibility.file,
                    following: followed.union([alias.id])
                )

            case .type:
                false

            case .other:
                true
            }
        }
    }
}

private extension AttributedTypeSyntax {
    /// Whether it is marked `@autoclosure`.
    var isAutoclosure: Bool {
        attributes.contains { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure"
        }
    }
}
