//
//  KnownFunction.swift
//  SwiftStatsCore
//
//  Whether a name that is called is surely no property of a type, though one
//  of that name gives a closure the call fits as well (PRD §7.8, issue 65):
//  it is a local function's or, by its bare name or after `self`, that of
//  one that the braces of the type around the call declare. That one must
//  take the call's arguments, by their labels and number: another says
//  nothing of the name. Nor is a bare name in no type, where a region shows
//  the error of a global property's getter.
//

import SwiftSyntax

/// Tells a function's name from a property's.
enum KnownFunction {
    /// Whether `node`, which `call` calls, is surely no property of a type by
    /// the code around it. Its name is `name`, a member's when `isMember`.
    static func isCalled(
        _ name: String,
        at node: DeclReferenceExprSyntax,
        isMember: Bool,
        by call: FunctionCallExprSyntax
    ) -> Bool {
        let base = node.parent?.as(MemberAccessExprSyntax.self)?.base?.as(DeclReferenceExprSyntax.self)
        guard isMember == false || base?.baseName.tokenKind == .keyword(.self) else {
            return false
        }
        var isStatic = false
        var current = node.parent
        while let scope = current {
            if let member = scope.as(MemberBlockItemSyntax.self) {
                isStatic = isOfType(member.decl)
            }
            if let members = scope.as(MemberBlockSyntax.self) {
                // The property may be another of the type's members.
                return members.members.contains { member in
                    isOfType(member.decl) == isStatic && isFunction(member.decl, named: name, takingThoseOf: call)
                } && members.members.contains { isProperty($0.decl, named: name) } == false
            }
            if isMember == false, let statements = scope.as(CodeBlockItemListSyntax.self),
               scope.parent?.is(SourceFileSyntax.self) == false,
               statements.contains(where: { isFunction($0.item, named: name, takingThoseOf: call) }) {
                return true
            }
            current = scope.parent
        }
        return true
    }

    /// Whether `member` is one of the type itself, not of its values.
    private static func isOfType(_ member: DeclSyntax) -> Bool {
        member.asProtocol(WithModifiersSyntax.self)?.modifiers.contains { modifier in
            modifier.name.tokenKind == .keyword(.static) || modifier.name.tokenKind == .keyword(.class)
        } == true
    }

    /// Whether `node` declares a function called `name` that takes the
    /// arguments of `call`.
    private static func isFunction(
        _ node: some SyntaxProtocol,
        named name: String,
        takingThoseOf call: FunctionCallExprSyntax
    ) -> Bool {
        guard let function = node.as(FunctionDeclSyntax.self), CallSignature.name(of: function.name) == name else {
            return false
        }
        return takes(function.signature.parameterClause.parameters, call)
    }

    /// Whether `parameters` take the arguments of `call` in order, each with
    /// its label, past those that may be left out. A first trailing closure
    /// shows no label, so it is given to the next that takes one.
    private static func takes(_ parameters: FunctionParameterListSyntax, _ call: FunctionCallExprSyntax) -> Bool {
        let first = call.trailingClosure == nil ? nil : call.arguments.count
        let labels = call.arguments.map { ClosureArgument.label($0.label) } + (first == nil ? [] : [nil])
            + call.additionalTrailingClosures.map { ClosureArgument.label($0.label) }
        var next = 0
        for (position, parameter) in parameters.enumerated() {
            let isVariadic = isVariadic(parameter)
            let after = parameters.dropFirst(position + 1)
            let isGiven = next < labels.count && (next == first
                ? takesTrailing(parameter, before: after, until: labels.dropFirst(next + 1))
                : labels[next] == ClosureArgument.label(parameter.firstName))
            guard isGiven else {
                if isOptional(parameter) {
                    continue
                }
                return false
            }
            next += 1
            while isVariadic, next < labels.count, next != first, labels[next] == nil {
                next += 1
            }
        }
        return next == labels.count
    }

    /// Whether a first trailing closure goes to `parameter`: not when no
    /// closure is of its type, nor when it may be left out and one of those
    /// `after` it, up to the one for the next of the `labels`, may not.
    private static func takesTrailing(
        _ parameter: FunctionParameterSyntax,
        before after: some Sequence<FunctionParameterSyntax>,
        until labels: ArraySlice<String?>
    ) -> Bool {
        let isNeeded = after
            .prefix { labels.isEmpty || ClosureArgument.label($0.firstName) != labels.first }
            .contains { isOptional($0) == false }
        return ClosureTypes.isPlain(parameter.type) == false && (isOptional(parameter) && isNeeded) == false
    }

    /// Whether a call may leave `parameter` out.
    private static func isOptional(_ parameter: FunctionParameterSyntax) -> Bool {
        parameter.defaultValue != nil || isVariadic(parameter)
    }

    /// Whether `parameter` takes any number of arguments.
    private static func isVariadic(_ parameter: FunctionParameterSyntax) -> Bool {
        parameter.ellipsis != nil || parameter.type.is(PackExpansionTypeSyntax.self)
    }

    /// Whether `node` declares a property called `name`.
    private static func isProperty(_ node: some SyntaxProtocol, named name: String) -> Bool {
        node.as(VariableDeclSyntax.self)?.bindings.contains { binding in
            binding.pattern.as(IdentifierPatternSyntax.self).map { CallSignature.name(of: $0.identifier) } == name
        } == true
    }
}
