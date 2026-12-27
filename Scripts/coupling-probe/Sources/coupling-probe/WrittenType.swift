//
//  WrittenType.swift
//  coupling-probe
//
//  What a written type says of a closure given for it: whether it is a
//  function's, whether what gets the closure can keep it, and the name that
//  can stand for one.
//

import SwiftSyntax

/// What a type as written says of a closure.
struct WrittenType {
    /// The types that any closure is of too.
    private static let ofAll: Set<String> = ["Any", "Copyable", "Escapable", "Sendable", "SendableMetatype"]

    /// The type when it is a name, or several joined with `&`; `Void` for
    /// `()`.
    private(set) var name: String?
    /// `function` for a function type, with `throws` when calling it can
    /// throw, and `kept` when a closure given for the type can be kept: an
    /// `@escaping` one, an `@autoclosure`'s and an optional, which is
    /// `optional` too when written with a `?` and `escaping` when marked so,
    /// as only a function's type can be. `plain` for a collection's, a
    /// tuple's or a metatype's, which no function's is. `generic` for a
    /// generic type of a declaration around it, or a pack of types.
    private(set) var words: [String] = []
    /// How many parameters a function type has; nil when they take any
    /// number of arguments.
    private(set) var count: Int?
    /// How many inputs a closure of that type is written with; nil when that
    /// isn't known: one for `Void`, or a generic type that can be, needs
    /// none.
    private(set) var inputs: Int?
    /// The type of a function type's only parameter when that is a name,
    /// which can stand for `Void`.
    private(set) var onlyInput: String?

    /// Whether a closure given for the type can only be called.
    var onlyCalls: Bool { words.contains("function") && words.contains("kept") == false }

    /// The type in short: `function` or `plain` for such a one, else its
    /// name; `any` when that says nothing of it.
    var short: String {
        if let word = words.first(where: { $0 == "function" || $0 == "plain" }) {
            return word
        }
        return name.flatMap { $0.contains(where: ":/".contains) ? nil : $0 } ?? "any"
    }

    /// Reads `type`, through its parentheses, attributes and `?`s.
    init(_ type: TypeSyntax) {
        var type = type
        while let inner = strip(type) {
            type = inner
        }
        if let function = type.as(FunctionTypeSyntax.self) {
            read(function)
        } else if type.as(TupleTypeSyntax.self)?.elements.isEmpty == true {
            name = "Void"
        } else if type.is(PackExpansionTypeSyntax.self) || Self.isGeneric(type.trimmedDescription, at: type) {
            words.append("generic")
        } else if let constrained = type.as(SomeOrAnyTypeSyntax.self) {
            let constraint = constrained.constraint.trimmedDescription
            name = Self.ofAll.contains(constraint) ? constraint : nil
        } else if [.arrayType, .dictionaryType, .inlineArrayType, .metatypeType, .tupleType].contains(type.kind) {
            words.append("plain")
        } else if [.identifierType, .memberType, .compositionType].contains(type.kind) {
            name = type.trimmedDescription
        }
    }

    /// Whether a declaration around `node` has a generic type called `name`,
    /// or one that `name` is a member of.
    private static func isGeneric(_ name: String, at node: some SyntaxProtocol) -> Bool {
        let first = name.prefix { $0 != "." }
        var around = node.parent
        while let outer = around {
            let generics = outer.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause?.parameters
            if generics?.contains(where: { $0.name.text == first }) == true {
                return true
            }
            around = outer.parent
        }
        return false
    }

    /// Reads a function type.
    private mutating func read(_ function: FunctionTypeSyntax) {
        words += function.effectSpecifiers?.throwsClause == nil ? ["function"] : ["function", "throws"]
        let isPack = function.parameters.contains { $0.type.is(PackExpansionTypeSyntax.self) }
        count = isPack || function.parameters.contains { $0.ellipsis != nil } ? nil : function.parameters.count
        guard function.parameters.count == 1, let only = function.parameters.first?.type else {
            inputs = isPack ? nil : function.parameters.count
            return
        }
        let input = Self(only)
        // An optional isn't `Void`.
        let canBeVoid = input.words.contains("kept") == false
        inputs = isPack || (canBeVoid && input.words.contains("generic")) ? nil : 1
        onlyInput = canBeVoid && input.name?.contains(":") == false ? input.name : nil
    }

    /// The type in `type`'s parentheses, `?` or attributes, whose words it
    /// adds; nil when it has none.
    private mutating func strip(_ type: TypeSyntax) -> TypeSyntax? {
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1 {
            return tuple.elements.first?.type
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            words += ["kept", "optional"]
            return optional.wrappedType
        }
        if let optional = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            words.append("kept")
            return optional.wrappedType
        }
        guard let attributed = type.as(AttributedTypeSyntax.self) else {
            return nil
        }
        let attributes = attributed.attributes.compactMap { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
        }
        words += attributes.contains("escaping") || attributes.contains("autoclosure") ? ["kept"] : []
        words += attributes.contains("escaping") ? ["escaping"] : []
        words += attributed.specifiers.contains { $0.trimmedDescription == "inout" } ? ["inout"] : []
        if attributes.contains("autoclosure"), let value = attributed.baseType.as(FunctionTypeSyntax.self) {
            return value.returnClause.type
        }
        return attributed.baseType
    }
}
