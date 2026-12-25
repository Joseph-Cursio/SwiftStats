//
//  LocalNameSpans.swift
//  coupling-probe
//
//  Where a name that a function or closure binds itself can be read, and so
//  hides a property of that name: its variables, parameters and captures,
//  and what its patterns bind.
//

import SwiftSyntax

/// Lists where the names one node binds can be read.
struct LocalNameSpans {
    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .variableDecl(let variable):
            variables(variable)

        case .ifExpr(let branch):
            conditions(branch.conditions, to: branch.body.endPositionBeforeTrailingTrivia)

        case .whileStmt(let loop):
            conditions(loop.conditions, to: loop.body.endPositionBeforeTrailingTrivia)

        case .guardStmt(let check):
            guarded(check)

        case .forStmt(let loop):
            found(
                names(in: Syntax(loop.pattern)),
                from: loop.sequence.endPositionBeforeTrailingTrivia,
                to: loop.body.endPositionBeforeTrailingTrivia
            )

        case .switchCaseItem(let item):
            matched(item)

        case .catchClause(let clause):
            caught(clause)

        case .closureExpr(let closure):
            bound(by: closure)

        default:
            parameters(of: node)
        }
    }

    /// The parameters a function, initialiser, subscript or accessor binds
    /// in its body.
    private func parameters(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .functionDecl(let function):
            parameters(function.signature.parameterClause, in: function.body)

        case .initializerDecl(let initialiser):
            parameters(initialiser.signature.parameterClause, in: initialiser.body)

        case .subscriptDecl(let member):
            parameters(member.parameterClause, in: member.accessorBlock)

        case .accessorDecl(let accessor):
            read([value(of: accessor)], in: accessor.body)

        default:
            []
        }
    }

    /// Parameters, by the names the body has for them.
    private func parameters(_ clause: FunctionParameterClauseSyntax, in body: (some SyntaxProtocol)?) -> [Span] {
        read(clause.parameters.map { ($0.secondName ?? $0.firstName).plainName }, in: body)
    }

    /// Names that all of `body` can read.
    private func read(_ names: [String], in body: (some SyntaxProtocol)?) -> [Span] {
        guard let body else {
            return []
        }
        return found(names, from: body.positionAfterSkippingLeadingTrivia, to: body.endPositionBeforeTrailingTrivia)
    }

    /// One span for each name, from `start` to `end`.
    private func found(_ names: [String], from start: AbsolutePosition, to end: AbsolutePosition) -> [Span] {
        names.filter { ["", "_"].contains($0) == false }.map { places.span(.localName, from: start, to: end).named($0) }
    }

    /// The name of a setter's or observer's value, given or not; empty for
    /// another accessor.
    private func value(of accessor: AccessorDeclSyntax) -> String {
        if let given = accessor.parameters {
            return given.name.plainName
        }
        return switch accessor.accessorSpecifier.tokenKind {
        case .keyword(.set), .keyword(.willSet):
            "newValue"

        case .keyword(.didSet):
            "oldValue"

        default:
            ""
        }
    }

    /// A block's variables, each from its own end, as its initial value
    /// can't read it. An `async let`'s has a kind of its own.
    private func variables(_ variable: VariableDeclSyntax) -> [Span] {
        guard variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.async) }) == false,
              let end = blockEnd(around: Syntax(variable)) else {
            return []
        }
        return variable.bindings.flatMap { binding in
            found(names(in: Syntax(binding.pattern)), from: binding.endPositionBeforeTrailingTrivia, to: end)
        }
    }

    /// The end of the block a statement is in, that of an `#if` being the
    /// one around it; nil for a type's member and for a file's own code,
    /// whose variables are global.
    private func blockEnd(around statement: Syntax) -> AbsolutePosition? {
        guard let item = statement.parent, item.is(CodeBlockItemSyntax.self),
              let list = item.parent, let owner = list.parent, owner.is(SourceFileSyntax.self) == false else {
            return nil
        }
        if owner.is(IfConfigClauseSyntax.self) {
            return owner.parent?.parent.flatMap(blockEnd)
        }
        return list.endPositionBeforeTrailingTrivia
    }

    /// The names an `if`'s or `while`'s conditions bind, each from its
    /// condition's end to `end`.
    private func conditions(_ conditions: ConditionElementListSyntax, to end: AbsolutePosition) -> [Span] {
        conditions.flatMap { found(names(in: $0), from: $0.endPositionBeforeTrailingTrivia, to: end) }
    }

    /// The names a `guard`'s conditions bind, which its `else` can't read.
    private func guarded(_ check: GuardStmtSyntax) -> [Span] {
        let start = check.endPositionBeforeTrailingTrivia
        let after = blockEnd(around: Syntax(check)).map { end in
            check.conditions.flatMap { found(names(in: $0), from: start, to: end) }
        }
        return conditions(check.conditions, to: check.elseKeyword.positionAfterSkippingLeadingTrivia) + (after ?? [])
    }

    /// The names one condition binds.
    private func names(in element: ConditionElementSyntax) -> [String] {
        if let binding = element.condition.as(OptionalBindingConditionSyntax.self) {
            return names(in: Syntax(binding.pattern))
        }
        return element.condition.as(MatchingPatternConditionSyntax.self).map { names(in: Syntax($0.pattern)) } ?? []
    }

    /// The names a `case`'s pattern binds, in its `where` and statements.
    private func matched(_ item: SwitchCaseItemSyntax) -> [Span] {
        guard let whole = item.parent?.parent?.parent?.as(SwitchCaseSyntax.self) else {
            return []
        }
        return found(
            names(in: Syntax(item.pattern)),
            from: item.pattern.endPositionBeforeTrailingTrivia,
            to: whole.endPositionBeforeTrailingTrivia
        )
    }

    /// The names a `catch`'s patterns bind: `error` when it has none.
    private func caught(_ clause: CatchClauseSyntax) -> [Span] {
        if clause.catchItems.isEmpty {
            return read(["error"], in: clause.body)
        }
        return clause.catchItems.flatMap { item in
            item.pattern.map { pattern in
                found(
                    names(in: Syntax(pattern)),
                    from: pattern.endPositionBeforeTrailingTrivia,
                    to: clause.body.endPositionBeforeTrailingTrivia
                )
            } ?? []
        }
    }

    /// A closure's captures and parameters.
    private func bound(by closure: ClosureExprSyntax) -> [Span] {
        guard let signature = closure.signature else {
            return []
        }
        var names = signature.capture?.items.map(\.name.plainName) ?? []
        switch signature.parameterClause {
        case .simpleInput(let parameters):
            names += parameters.map(\.name.plainName)

        case .parameterClause(let clause):
            names += clause.parameters.map { ($0.secondName ?? $0.firstName).plainName }

        case nil:
            break
        }
        return found(
            names,
            from: signature.endPositionBeforeTrailingTrivia,
            to: closure.endPositionBeforeTrailingTrivia
        )
    }

    /// The names a pattern binds, those in a tuple or a `case`'s too.
    private func names(in pattern: Syntax) -> [String] {
        if let name = pattern.as(IdentifierPatternSyntax.self) {
            return [name.identifier.plainName]
        }
        return pattern.children(viewMode: .sourceAccurate).flatMap { names(in: $0) }
    }
}
