//
//  StatementSpans.swift
//  coupling-probe
//
//  The spans of statements: the blocks each runs, its later conditions,
//  its patterns, and the words that leave a block. An `if` or `switch`
//  used as an expression is the same node, so it is here too.
//

import SwiftSyntax

/// Lists the spans one node of a statement makes.
struct StatementSpans {
    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .codeBlockItem(let statement):
            // Without the `;` after it.
            [places.span(.statement, statement.item)]

        case .conditionElementList(let conditions):
            laterConditions(of: conditions)

        case .ifExpr(let branch):
            spans(of: branch)

        case .doStmt(let attempt):
            spans(of: attempt)

        case .forStmt(let loop):
            spans(of: loop)

        case .labeledStmt(let labelled):
            [places.span(.labelled, labelled).labelled(labelled.label.plainName)]

        case .switchExpr(let choice):
            choice.cases.flatMap { spans(of: $0, in: choice) }

        default:
            simple(node)
        }
    }

    /// The spans of a statement with one block, or that leaves one.
    private func simple(_ node: Syntax) -> [Span] {
        if let check = node.as(GuardStmtSyntax.self) {
            return [block(.guardElse, check.body)]
        }
        if let loop = node.as(WhileStmtSyntax.self) {
            return [block(.loopBody, loop.body), places.span(.tested, loop.conditions).with(places.start(of: loop))]
        }
        if let loop = node.as(RepeatStmtSyntax.self) {
            let condition = places.span(.repeatCondition, loop.condition).with(places.start(of: loop.body))
            return [block(.repeatBody, loop.body), condition]
        }
        if let last = node.as(DeferStmtSyntax.self) {
            return [block(.deferBody, last.body)]
        }
        if node.is(FallThroughStmtSyntax.self) {
            return [places.span(.fallsThrough, node)]
        }
        let label = node.as(BreakStmtSyntax.self)?.label ?? node.as(ContinueStmtSyntax.self)?.label
        return leavingWord(node).map { [places.span(.leave, node).named($0).labelled(label?.plainName)] } ?? []
    }

    /// The conditions after the first, and the pattern of a first one that
    /// matches a case: what the pattern holds runs only when the case, or
    /// what stands before it in a tuple, matches.
    private func laterConditions(of conditions: ConditionElementListSyntax) -> [Span] {
        var found = conditions.dropFirst().map { places.span(.laterCondition, $0) }
        let first = conditions.first?.condition.as(MatchingPatternConditionSyntax.self)
        if let pattern = first?.pattern.as(ExpressionPatternSyntax.self)?.expression,
           pattern.is(FunctionCallExprSyntax.self) || pattern.is(TupleExprSyntax.self) {
            found.append(places.span(.laterCondition, pattern))
        }
        return found
    }

    /// An `if`'s block, and what its `else` runs.
    private func spans(of branch: IfExprSyntax) -> [Span] {
        let then = block(.then, branch.body)
        let start = places.start(of: branch.body)
        switch branch.elseBody {
        case .codeBlock(let body):
            return [then, block(.otherwise, body).with(start)]

        case .ifExpr(let next):
            return [then, places.span(.otherwise, next).with(start)]

        case nil:
            return [then]
        }
    }

    /// A `for`'s block and filter, and the loop when it can throw.
    private func spans(of loop: ForStmtSyntax) -> [Span] {
        let start = places.start(of: loop)
        var found = [block(.loopBody, loop.body), places.span(.tested, loop.pattern).with(start)]
        if loop.caseKeyword != nil {
            found.append(places.span(.forFilter, loop.pattern))
        }
        if let filter = loop.whereClause {
            found += [places.span(.forFilter, filter), places.span(.tested, filter).with(start)]
        }
        if loop.tryKeyword != nil {
            found.append(places.span(.throwingLoop, loop))
        }
        return found
    }

    /// A `do`'s blocks, and the whole when it catches.
    private func spans(of attempt: DoStmtSyntax) -> [Span] {
        let start = places.start(of: attempt)
        var found = [block(.doBody, attempt.body).with(start)]
        guard attempt.catchClauses.isEmpty == false else {
            return found
        }
        found.append(places.span(.doStatement, attempt).flagged(attempt.catchClauses.contains(where: catchesAll)))
        for clause in attempt.catchClauses {
            found.append(block(.catchBody, clause.body).with(start))
            if clause.catchItems.isEmpty == false {
                found.append(places.span(.tested, clause.catchItems).with(start))
            }
            found += clause.catchItems.map { places.span(.catchItem, $0) }
        }
        return found
    }

    /// A `switch`'s case and its label; one in an `#if` too.
    private func spans(of element: SwitchCaseListSyntax.Element, in choice: SwitchExprSyntax) -> [Span] {
        switch element {
        case .switchCase(let branch):
            let start = places.start(of: choice)
            let whole = places.span(.switchCase, branch).with(start).flagged(endsByLeaving(branch.statements))
            return [whole, places.span(.caseLabel, branch.label).with(start)]

        case .ifConfigDecl(let conditional):
            return conditional.clauses.flatMap { clause -> [Span] in
                guard case .switchCases(let cases) = clause.elements else {
                    return []
                }
                return cases.flatMap { spans(of: $0, in: choice) }
            }
        }
    }

    /// `return`, `throw`, `break` or `continue` when `node` is one.
    private func leavingWord(_ node: Syntax) -> String? {
        switch node.kind {
        case .returnStmt, .throwStmt, .breakStmt, .continueStmt:
            node.firstToken(viewMode: .sourceAccurate)?.text

        default:
            nil
        }
    }

    /// A block, and whether its last statement leaves it.
    private func block(_ kind: SpanKind, _ body: CodeBlockSyntax) -> Span {
        places.span(kind, body).flagged(endsByLeaving(body.statements))
    }

    /// Whether the last of `statements` leaves their block.
    private func endsByLeaving(_ statements: CodeBlockItemListSyntax) -> Bool {
        guard let last = statements.last else {
            return false
        }
        return leavingWord(Syntax(last.item)) != nil
    }

    /// Whether a `catch` has no pattern, or one that only names the error.
    private func catchesAll(_ clause: CatchClauseSyntax) -> Bool {
        clause.catchItems.isEmpty || clause.catchItems.contains { item in
            guard item.whereClause == nil, let pattern = item.pattern else {
                return false
            }
            let bound = pattern.as(ValueBindingPatternSyntax.self)?.pattern ?? pattern
            return bound.is(IdentifierPatternSyntax.self) || bound.is(WildcardPatternSyntax.self)
        }
    }
}
