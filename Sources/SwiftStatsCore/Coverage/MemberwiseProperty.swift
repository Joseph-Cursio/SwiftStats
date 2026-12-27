//
//  MemberwiseProperty.swift
//  SwiftStatsCore
//
//  The stored properties a struct's memberwise initialiser takes, in order
//  (`ClosureInitializer`): all but a `let` with a value. A call may leave
//  out a `var` that has a value, is written as an optional or is lazy, one
//  with a property wrapper, which may give it a value, and one in an `#if`,
//  which may not be compiled. One with a result builder that isn't a
//  function's calls the closure it is given, so it is told by an attribute
//  named as builders are (`@ViewBuilder let content: Content`).
//

import SwiftSyntax

/// A property that a memberwise initialiser takes.
struct MemberwiseProperty {
    /// The parameter for it.
    let parameter: ClosureInitializer.Parameter
    /// The access level it is written with, else `internal`.
    let level: AccessLevel

    /// The property that `binding` of `variable` declares, its type `type`
    /// when it writes none itself; nil when the initialiser takes none.
    private init?(
        _ binding: PatternBindingSyntax,
        of variable: VariableDeclSyntax,
        type: TypeSyntax?,
        isConditional: Bool
    ) {
        let isVariable = variable.bindingSpecifier.tokenKind == .keyword(.var)
        guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier, Self.isStored(binding),
              isVariable || binding.initializer == nil else {
            return nil
        }
        let written = binding.typeAnnotation?.type ?? type
        let isOptionalType = written?.is(OptionalTypeSyntax.self) == true
            || written?.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) == true
        let hasBuilder = variable.attributes.contains { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription.hasSuffix("Builder") == true
        }
        let isLazy = variable.modifiers.contains { $0.name.tokenKind == .keyword(.lazy) }
        let hasValue = binding.initializer != nil || isOptionalType || isLazy
        let closure = written == nil ? binding.initializer?.value.as(ClosureExprSyntax.self) : nil
        let initial = closure.map { ClosureType(use: .kept, inputs: ClosureInputs(of: $0)) }
        level = AccessLevel.written(in: variable.modifiers) ?? .internal
        parameter = ClosureInitializer.Parameter(
            label: CallSignature.name(of: name),
            type: written,
            isOptional: isConditional || (isVariable && (hasValue || variable.attributes.isEmpty == false)),
            isVariadic: false,
            isProperty: true,
            fallback: initial ?? (hasBuilder ? ClosureType(use: .called, inputs: nil) : nil)
        )
    }

    /// Those of the struct `node`.
    static func all(in node: StructDeclSyntax) -> [Self] {
        all(in: node.memberBlock.members, isConditional: false)
    }

    /// Those that `members` declare, in an `#if` when `isConditional`.
    private static func all(in members: MemberBlockItemListSyntax, isConditional: Bool) -> [Self] {
        members.flatMap { member -> [Self] in
            if let conditional = member.decl.as(IfConfigDeclSyntax.self) {
                return conditional.clauses.flatMap { clause in
                    clause.elements?.as(MemberBlockItemListSyntax.self).map { all(in: $0, isConditional: true) } ?? []
                }
            }
            guard let variable = member.decl.as(VariableDeclSyntax.self), isOfInstances(variable) else {
                return []
            }
            // In `var a, b: Int` the type is that of both.
            var type: TypeSyntax?
            let properties = variable.bindings.reversed().compactMap { binding in
                type = binding.typeAnnotation?.type ?? (binding.initializer == nil ? type : nil)
                return Self(binding, of: variable, type: type, isConditional: isConditional)
            }
            return properties.reversed()
        }
    }

    /// Whether `variable` declares properties of instances, not the type's.
    private static func isOfInstances(_ variable: VariableDeclSyntax) -> Bool {
        variable.modifiers.contains { $0.name.tokenKind == .keyword(.static) } == false
    }

    /// Whether what `binding` declares is stored: it has no accessors but
    /// those told of a change.
    private static func isStored(_ binding: PatternBindingSyntax) -> Bool {
        switch binding.accessorBlock?.accessors {
        case nil:
            return true

        case .getter:
            return false

        case .accessors(let accessors):
            return accessors.allSatisfy { accessor in
                [.keyword(.willSet), .keyword(.didSet)].contains(accessor.accessorSpecifier.tokenKind)
            }
        }
    }
}
