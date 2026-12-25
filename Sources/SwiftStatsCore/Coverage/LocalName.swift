//
//  LocalName.swift
//  SwiftStatsCore
//
//  What a bare name read in some code is there (PRD §7.8, issue 65): a local
//  variable, a parameter, what a pattern binds or what a closure captures
//  hides a property of the same name, whose getter may throw. Reading one
//  throws nothing, unless it is an `async let` that is awaited or has a
//  getter that throws.
//

import SwiftSyntax

/// What a name bound in the code around a read of it is.
enum LocalName: Hashable {
    /// An `async let`, which throws its error where it is awaited.
    case asyncLet
    /// A variable whose getter can throw.
    case getter
    /// Anything else, which can't throw.
    case value

    /// Finds the names that a pattern binds.
    private final class Names: SyntaxVisitor {
        /// The names found.
        private(set) var names: Set<String> = []

        override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
            names.insert(CallSignature.name(of: node.identifier))
            return .skipChildren
        }

        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        deinit {
            // Nothing to release: the collector holds only value types.
        }
    }

    /// The name of the error in a `catch` with no pattern.
    private static let error = "error"

    /// What `name` is where `node` reads it; nil when nothing in the
    /// function around `node` binds it.
    static func of(_ name: String, at node: Syntax) -> Self? {
        var child = node
        var isInFunction = false
        // A type's member finds the type's own properties first.
        while let parent = child.parent, parent.is(MemberBlockSyntax.self) == false {
            // To a function, a file's variables are properties like others.
            if isInFunction, parent.parent?.is(SourceFileSyntax.self) == true {
                return nil
            }
            if let found = bound(name, before: child, in: parent) {
                return found
            }
            isInFunction = isInFunction || parent.is(FunctionDeclSyntax.self)
            child = parent
        }
        return nil
    }

    /// What `name` is that `parent` binds for its `child`; nil when it
    /// doesn't.
    private static func bound(_ name: String, before child: Syntax, in parent: Syntax) -> Self? {
        switch parent.kind {
        case .codeBlockItemList:
            let earlier = parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }
            return earlier.reversed().lazy.compactMap { declared(name, by: $0) }.first

        case .patternBindingList:
            let earlier = parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }
            return earlier.contains { binds(name, $0.as(PatternBindingSyntax.self)?.pattern) } ? .value : nil

        case .conditionElementList:
            let earlier = parent.children(viewMode: .sourceAccurate).prefix { $0.id != child.id }
            return earlier.contains { binds(name, condition: $0) } ? .value : nil

        default:
            return names(for: child, in: parent).contains(name) ? .value : nil
        }
    }

    /// What `name` is after the statement `item`; nil when that doesn't
    /// declare it.
    private static func declared(_ name: String, by item: Syntax) -> Self? {
        let statement = item.as(CodeBlockItemSyntax.self).map { Syntax($0.item) }
        if let check = statement?.as(GuardStmtSyntax.self) {
            return check.conditions.contains { binds(name, condition: Syntax($0)) } ? .value : nil
        }
        if let conditional = statement?.as(IfConfigDeclSyntax.self) {
            return declared(name, by: conditional)
        }
        guard let variable = statement?.as(VariableDeclSyntax.self),
              let binding = variable.bindings.first(where: { binds(name, $0.pattern) }) else {
            return nil
        }
        if variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.async) }) {
            return .asyncLet
        }
        guard case .accessors(let accessors) = binding.accessorBlock?.accessors else {
            return .value
        }
        return accessors.contains { $0.effectSpecifiers?.throwsClause != nil } ? .getter : .value
    }

    /// What `name` is after `conditional`, an `#if`; nil unless every branch
    /// declares it, an `#else` among them, as which is compiled isn't known.
    private static func declared(_ name: String, by conditional: IfConfigDeclSyntax) -> Self? {
        let found = conditional.clauses.map { clause in
            let statements = clause.elements?.as(CodeBlockItemListSyntax.self)?.reversed() ?? []
            return statements.lazy.compactMap { declared(name, by: Syntax($0)) }.first
        }
        guard conditional.clauses.last?.condition == nil, found.contains(nil) == false else {
            return nil
        }
        // One that may throw counts first.
        return [.asyncLet, .getter].first(where: found.contains) ?? .value
    }

    /// The names that `parent` binds for its `child`: a function's or
    /// closure's parameters, and what the pattern of a loop, a `case` or a
    /// `catch` and the conditions of an `if` or `while` bind.
    private static func names(for child: Syntax, in parent: Syntax) -> Set<String> {
        // A pattern's names are known in the body and the `where` clause.
        if child.is(WhereClauseSyntax.self) {
            return names(in: [
                parent.as(CatchItemSyntax.self)?.pattern ?? parent.as(ForStmtSyntax.self)?.pattern
                    ?? parent.as(SwitchCaseItemSyntax.self)?.pattern
            ])
        }
        if let clause = parent.as(ClosureExprSyntax.self) {
            return clause.signature.map(names) ?? []
        }
        if child.is(CodeBlockItemListSyntax.self) {
            let label = parent.as(SwitchCaseSyntax.self)?.label.as(SwitchCaseLabelSyntax.self)
            return names(in: label?.caseItems.map(\.pattern) ?? [])
        }
        guard child.is(CodeBlockSyntax.self) || child.is(AccessorBlockSyntax.self) else {
            return []
        }
        return names(forBody: child, of: parent)
    }

    /// The names that `owner` binds for `body`.
    private static func names(forBody body: Syntax, of owner: Syntax) -> Set<String> {
        switch owner.kind {
        case .accessorDecl:
            let name = owner.as(AccessorDeclSyntax.self)?.parameters?.name
            return name.map { [CallSignature.name(of: $0)] } ?? []

        case .catchClause:
            let items = owner.as(CatchClauseSyntax.self)?.catchItems
            return items?.isEmpty == false ? names(in: items?.map(\.pattern) ?? []) : [error]

        case .forStmt:
            return names(in: [owner.as(ForStmtSyntax.self)?.pattern])

        case .functionDecl, .initializerDecl, .subscriptDecl:
            let clause = owner.as(FunctionDeclSyntax.self)?.signature.parameterClause
                ?? owner.as(InitializerDeclSyntax.self)?.signature.parameterClause
                ?? owner.as(SubscriptDeclSyntax.self)?.parameterClause
            return Set(clause?.parameters.map { CallSignature.name(of: $0.secondName ?? $0.firstName) } ?? [])

        case .ifExpr:
            // Its `else` doesn't have them.
            let branch = owner.as(IfExprSyntax.self)
            return branch.map { Syntax($0.body).id } == body.id ? names(in: branch?.conditions) : []

        case .whileStmt:
            return names(in: owner.as(WhileStmtSyntax.self)?.conditions)

        default:
            return []
        }
    }

    /// The names that `patterns` bind.
    private static func names(in patterns: [PatternSyntax?]) -> Set<String> {
        let finder = Names(viewMode: .sourceAccurate)
        for case let pattern? in patterns {
            finder.walk(pattern)
        }
        return finder.names
    }

    /// The names that `conditions` bind.
    private static func names(in conditions: ConditionElementListSyntax?) -> Set<String> {
        names(in: conditions?.map(pattern) ?? [])
    }

    /// The names of a closure's parameters and captures, by `signature`.
    private static func names(in signature: ClosureSignatureSyntax) -> Set<String> {
        let captures = signature.capture?.items.map(\.name) ?? []
        let parameters: [TokenSyntax] = switch signature.parameterClause {
        case .parameterClause(let clause):
            clause.parameters.map { $0.secondName ?? $0.firstName }

        case .simpleInput(let names):
            names.map(\.name)

        case nil:
            []
        }
        return Set((captures + parameters).map(CallSignature.name))
    }

    /// The pattern of `condition`, if it has one.
    private static func pattern(of condition: ConditionElementSyntax) -> PatternSyntax? {
        switch condition.condition {
        case .matchingPattern(let matching):
            matching.pattern

        case .optionalBinding(let binding):
            binding.pattern

        default:
            nil
        }
    }

    /// Whether `pattern` binds `name`.
    private static func binds(_ name: String, _ pattern: PatternSyntax?) -> Bool {
        names(in: [pattern]).contains(name)
    }

    /// Whether `condition`, of an `if`, `guard` or `while`, binds `name`.
    private static func binds(_ name: String, condition: Syntax) -> Bool {
        binds(name, condition.as(ConditionElementSyntax.self).flatMap(pattern))
    }
}
