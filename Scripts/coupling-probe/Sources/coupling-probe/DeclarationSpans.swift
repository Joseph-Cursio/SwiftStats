//
//  DeclarationSpans.swift
//  coupling-probe
//
//  The spans of declarations: the braces of functions and accessors,
//  parameters' default values, the initial values of types' stored
//  properties, initialisers' parameters, type aliases, getters that throw,
//  what an `async let` binds, and closures, with what each is given to.
//

import SwiftSyntax

/// Lists the spans one node of a declaration, or a closure, makes.
struct DeclarationSpans {
    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .codeBlock, .accessorBlock:
            isBody(node) ? [places.span(.body, node)] : []

        case .initializerClause(let clause):
            value(clause)

        case .initializerDecl(let declaration):
            declaration.signature.parameterClause.parameters.map(parameter)

        case .typeAliasDecl(let alias):
            [typed(places.span(.typeAlias, node), alias.initializer.value).labelled(text(alias.name))]

        case .accessorDecl(let accessor):
            throwingGetter(accessor)

        case .variableDecl(let variable):
            asyncLets(variable)

        case .closureExpr:
            [closure(node)]

        default:
            []
        }
    }

    /// Whether a block is a function's or a getter's, not a statement's or
    /// a list of accessors.
    private func isBody(_ node: Syntax) -> Bool {
        if let block = node.as(AccessorBlockSyntax.self) {
            return block.accessors.is(CodeBlockItemListSyntax.self)
        }
        let owners: [AnyKeyPath] = [
            \FunctionDeclSyntax.body,
            \InitializerDeclSyntax.body,
            \DeinitializerDeclSyntax.body,
            \AccessorDeclSyntax.body
        ]
        return node.keyPathInParent.map(owners.contains) ?? false
    }

    /// The span of a default value, or of a type's property's initial value.
    private func value(_ clause: InitializerClauseSyntax) -> [Span] {
        if clause.keyPathInParent == \FunctionParameterSyntax.defaultValue
            || clause.keyPathInParent == \EnumCaseParameterSyntax.defaultValue {
            return [places.span(.defaultArgument, clause.value)]
        }
        guard let binding = clause.parent?.as(PatternBindingSyntax.self),
              let variable = binding.parent?.parent?.as(VariableDeclSyntax.self),
              variable.parent?.is(MemberBlockItemSyntax.self) == true else {
            return []
        }
        let isLazy = variable.modifiers.contains { $0.name.tokenKind == .keyword(.lazy) }
        let written = binding.typeAnnotation?.type.trimmedDescription
        return [places.span(.initialValue, clause.value).named(written).flagged(isLazy)]
    }

    /// An initialiser's parameter. One that takes any number of values keeps
    /// closures in an array, so its type isn't a closure's.
    private func parameter(_ parameter: FunctionParameterSyntax) -> Span {
        let span = places.span(.parameter, parameter).labelled(text(parameter.firstName))
        return parameter.ellipsis == nil ? typed(span, parameter.type) : span
    }

    /// A property's getter when it can throw.
    private func throwingGetter(_ accessor: AccessorDeclSyntax) -> [Span] {
        let binding = accessor.parent?.parent?.parent?.as(PatternBindingSyntax.self)
        guard accessor.accessorSpecifier.tokenKind == .keyword(.get),
              accessor.effectSpecifiers?.throwsClause != nil,
              let property = binding?.pattern.as(IdentifierPatternSyntax.self) else {
            return []
        }
        return [places.span(.throwingGetter, accessor).named(text(property.identifier))]
    }

    /// The names an `async let` binds, each from there to its block's end.
    private func asyncLets(_ variable: VariableDeclSyntax) -> [Span] {
        guard variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.async) }),
              let block = variable.parent?.parent else {
            return []
        }
        return variable.bindings.flatMap { names(in: $0.pattern) }.map { name in
            places
                .span(
                    .asyncLet,
                    from: variable.endPositionBeforeTrailingTrivia,
                    to: block.endPositionBeforeTrailingTrivia
                )
                .named(name)
        }
    }

    /// The names `pattern` binds, those in a tuple too.
    private func names(in pattern: PatternSyntax) -> [String] {
        if let tuple = pattern.as(TuplePatternSyntax.self) {
            return tuple.elements.flatMap { names(in: $0.pattern) }
        }
        return pattern.as(IdentifierPatternSyntax.self).map { [text($0.identifier)] } ?? []
    }

    /// A name without its backticks.
    private func text(_ token: TokenSyntax) -> String {
        token.identifier?.name ?? token.text
    }

    /// A closure, with the function it is given to.
    private func closure(_ node: Syntax) -> Span {
        var outer = node
        while let tuple = outer.parent?.parent?.parent?.as(TupleExprSyntax.self),
              outer.keyPathInParent == \LabeledExprSyntax.expression, tuple.elements.count == 1 {
            outer = Syntax(tuple)
        }
        let isValue = outer.keyPathInParent == \InitializerClauseSyntax.value
        return places
            .span(.closure, node)
            .named(receiver(of: outer).flatMap(written))
            .labelled(label(of: outer))
            .flagged(isValue)
    }

    /// The label of the argument `node` is.
    private func label(of node: Syntax) -> String? {
        if let trailing = node.parent?.as(MultipleTrailingClosureElementSyntax.self) {
            return text(trailing.label)
        }
        return node.parent?.as(LabeledExprSyntax.self).map { $0.label.map(text) ?? "_" }
    }

    /// The function of the call `node` is a direct argument of.
    private func receiver(of node: Syntax) -> ExprSyntax? {
        if node.keyPathInParent == \FunctionCallExprSyntax.trailingClosure {
            return node.parent?.as(FunctionCallExprSyntax.self)?.calledExpression
        }
        guard node.keyPathInParent == \LabeledExprSyntax.expression
            || node.keyPathInParent == \MultipleTrailingClosureElementSyntax.closure else {
            return nil
        }
        return node.parent?.parent?.parent?.as(FunctionCallExprSyntax.self)?.calledExpression
    }

    /// A called name as written, without generic arguments: `Client`,
    /// `Space.Client.init`, `.init`; nil for any other expression.
    private func written(_ called: ExprSyntax) -> String? {
        if let specialized = called.as(GenericSpecializationExprSyntax.self) {
            return written(specialized.expression)
        }
        if let reference = called.as(DeclReferenceExprSyntax.self) {
            return text(reference.baseName)
        }
        guard let access = called.as(MemberAccessExprSyntax.self) else {
            return nil
        }
        let name = text(access.declName.baseName)
        guard let base = access.base else {
            return "." + name
        }
        return written(base).map { "\($0).\(name)" }
    }

    /// `span`, flagged when `type` is a function type without `@escaping`,
    /// so what is given a closure for it can only call it, or with the name
    /// that is the type. An optional closure can be kept, and one given for
    /// an `@autoclosure` is what that returns.
    private func typed(_ span: Span, _ type: TypeSyntax) -> Span {
        if let tuple = type.as(TupleTypeSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 {
            return typed(span, only.type)
        }
        guard let attributed = type.as(AttributedTypeSyntax.self) else {
            let isName = type.is(IdentifierTypeSyntax.self) || type.is(MemberTypeSyntax.self)
            return span.flagged(type.is(FunctionTypeSyntax.self)).named(isName ? type.trimmedDescription : nil)
        }
        let isOther = attributed.attributes.contains { element in
            let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
            return name == "escaping" || name == "autoclosure"
        }
        return isOther ? span : typed(span, attributed.baseType)
    }
}
