//
//  DeclarationSpans.swift
//  coupling-probe
//
//  The spans of declarations: the braces of functions and accessors,
//  parameters' default values, the initial values of types' stored
//  properties, what an `async let` binds, and closures, with what each is
//  given to.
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

        case .variableDecl(let variable):
            asyncLets(variable) + asyncValues(variable)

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

    /// The values of an `async let`, each an `attempt` and `awaited`.
    private func asyncValues(_ variable: VariableDeclSyntax) -> [Span] {
        guard variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.async) }) else {
            return []
        }
        return variable.bindings.compactMap(\.initializer?.value).flatMap { value in
            [places.span(.attempt, value).named("async"), places.span(.awaited, value)]
        }
    }

    /// The names `pattern` binds, those in a tuple too.
    private func names(in pattern: PatternSyntax) -> [String] {
        if let tuple = pattern.as(TuplePatternSyntax.self) {
            return tuple.elements.flatMap { names(in: $0.pattern) }
        }
        return pattern.as(IdentifierPatternSyntax.self).map { [$0.identifier.plainName] } ?? []
    }

    /// A closure, with the function it is given to.
    private func closure(_ node: Syntax) -> Span {
        var outer = node
        while let tuple = outer.parent?.parent?.parent?.as(TupleExprSyntax.self),
              outer.keyPathInParent == \LabeledExprSyntax.expression, tuple.elements.count == 1 {
            outer = Syntax(tuple)
        }
        let isValue = outer.keyPathInParent == \InitializerClauseSyntax.value
        let call = call(of: outer)
        return places
            .span(.closure, node)
            .named((call?.calledExpression).flatMap(written))
            .labelled(label(of: outer))
            .flagged(isValue)
            .given(call?.argumentLabels)
            .taking(call?.argumentInputs)
            .counted(call.flatMap { index(of: outer, in: $0) })
    }

    /// The label of the argument `node` is.
    private func label(of node: Syntax) -> String? {
        if let trailing = node.parent?.as(MultipleTrailingClosureElementSyntax.self) {
            return trailing.label.plainName
        }
        return node.parent?.as(LabeledExprSyntax.self).map { $0.label.map(\.plainName) ?? "_" }
    }

    /// How many arguments of `call` come before `node`, one of them.
    private func index(of node: Syntax, in call: FunctionCallExprSyntax) -> Int? {
        if let argument = node.parent?.as(LabeledExprSyntax.self) {
            return call.arguments.firstIndex { $0.id == argument.id }
                .map { call.arguments.distance(from: call.arguments.startIndex, to: $0) }
        }
        guard let trailing = node.parent?.as(MultipleTrailingClosureElementSyntax.self) else {
            return call.arguments.count
        }
        let closures = call.additionalTrailingClosures
        return closures.firstIndex { $0.id == trailing.id }
            .map { call.arguments.count + 1 + closures.distance(from: closures.startIndex, to: $0) }
    }

    /// The call `node` is a direct argument of.
    private func call(of node: Syntax) -> FunctionCallExprSyntax? {
        if node.keyPathInParent == \FunctionCallExprSyntax.trailingClosure {
            return node.parent?.as(FunctionCallExprSyntax.self)
        }
        guard node.keyPathInParent == \LabeledExprSyntax.expression
            || node.keyPathInParent == \MultipleTrailingClosureElementSyntax.closure else {
            return nil
        }
        return node.parent?.parent?.parent?.as(FunctionCallExprSyntax.self)
    }

    /// A called name as written, without generic arguments: `Client`,
    /// `Space.Client.init`, `.init`; nil for any other expression.
    private func written(_ called: ExprSyntax) -> String? {
        if let specialized = called.as(GenericSpecializationExprSyntax.self) {
            return written(specialized.expression)
        }
        if let reference = called.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.plainName
        }
        guard let access = called.as(MemberAccessExprSyntax.self) else {
            return nil
        }
        let name = access.declName.baseName.plainName
        guard let base = access.base else {
            return "." + name
        }
        return written(base).map { "\($0).\(name)" }
    }
}
