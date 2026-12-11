//
//  LiteralEditGen.swift
//  SwiftStatsCoreTests
//
//  One literal of a real file changed, for P4.5, the negative control of
//  the identity properties (design §3, §4.2): a corpus file, drawn by its
//  index, and one of its literals. The choice rules (design §3) keep the
//  literals a change to which must move a body hash and no key: a
//  literal's innermost syntax is a body expression or statement (it lies
//  in the body of a function, initialiser, deinitialiser, accessor,
//  subscript or computed property), outside any signature (a parameter
//  clause, a default argument, a return clause, a closure's signature, a
//  generic parameter, argument or `where` clause, as a value-generic
//  argument is), outside any attribute, and outside any `#if` clause's
//  condition and `#sourceLocation`. A file-scope statement's literal is
//  kept too, outside those, and marked: the top-level code record's hash
//  holds every file-scope statement (a global's initialiser is a
//  declaration and is refused). Half the draws take a file, and one of
//  its literals, from the whole corpus; the other half take one literal
//  of the file-scope statements the corpus holds, macro expansions
//  apart, so P4.5 reaches top-level code of each kind the collector's
//  statement walk treats apart (an expression, another statement, one in
//  an `#if` clause), which few fixture files hold. A draw of a file with
//  no such literal is drawn again, its branch included, and a draw from
//  the file-scope statements never is, so the second branch takes
//  1 / (2 - q) of the cases, q the share of files with no such literal:
//  52 of the 150 fixture files, so about 60% of the cases change
//  top-level code (592 of 1,000 drawn from one seed), not half. The
//  change appends a digit `1` to an integer or a float and an `x` to a
//  segment of a one-line string literal, and swaps `true` and `false`,
//  so it changes that token's text and nothing else of the parse, which
//  the generator checks.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of one literal of a corpus file, changed.
enum LiteralEditGen {
    /// The largest literal index drawn, taken modulo a file's count of
    /// literals the rules allow (assumed: past any fixture file's count,
    /// so the index falls about evenly over them).
    static let largestPick = 65_535

    /// What the meta-test and P4.5's tally count for each kind of literal.
    static let kindLabels: [LiteralSite.Kind: String] = [
        .boolean: "a Boolean literal", .float: "a float literal", .integer: "an integer literal",
        .string: "a string literal's segment"
    ]
    /// What they count when the literal is on the file's first line.
    static let firstLine = "a literal on line 1"
    /// What they count when the literal is in a file-scope statement.
    static let topLevel = "a literal in a file-scope statement"
    /// What they count when that statement is an expression other than a
    /// macro expansion, which P4.5 needs: a walk dropping expressions
    /// fails its law there.
    static let topLevelExpression = "a literal in a file-scope expression"
    /// What they count when that statement is a loop, `if`, `guard`,
    /// `switch` or other statement, which P4.5 needs: a walk dropping
    /// them fails its law there.
    static let topLevelStatement = "a literal in a file-scope loop, if, guard or other statement"
    /// What they count when that statement, not a macro expansion, lies in
    /// a file-scope `#if` clause, which P4.5 needs: a walk skipping `#if`
    /// clauses fails its law there.
    static let topLevelClause = "a literal in a statement of a file-scope #if clause"
    /// How a case picks its literal: 0 from a file drawn from the whole
    /// corpus, 1 from the literals of file-scope statements the corpus
    /// holds (`topLevelSites(in:)`).
    static let siteBranches = 0...1

    /// A file of `corpus`, which must hold some file with a literal the
    /// rules allow, and one such literal of it, changed: half the draws
    /// (when the corpus has any) take a literal from `topLevelSites(in:)`,
    /// the other half one of a file drawn from the whole corpus. A draw of
    /// a file with no such literal is drawn again, its branch included, so
    /// more than half the cases come from `topLevelSites(in:)`: about 60%
    /// of the fixtures' (the type's header says why).
    static func cases(in corpus: [CorpusSource]) -> Generator<LiteralCase, AnySequence<Any>> {
        let pooled = topLevelSites(in: corpus)
        let draws = zip(
            Gen<Int>.value(in: siteBranches),
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: 0...largestPick)
        )
        return draws
            .compactMap { branch, index, pick in
                guard branch == 1, pooled.isEmpty == false else {
                    return LiteralCase(source: corpus[index], fileIndex: index, pick: pick)
                }
                let drawn = pooled[pick % pooled.count]
                return LiteralCase(source: corpus[drawn.file], fileIndex: drawn.file, site: drawn.site)
            }
            .eraseToAny()
    }

    /// Every literal of `corpus` the rules allow that lies in a file-scope
    /// statement other than a macro expansion, with its file's index, in
    /// order; kept, so a case drawn from them doesn't reparse its file for
    /// its sites. Only files whose top level holds a statement are read
    /// (`CorpusSource.hasFileScopeStatement`): reading every fixture file's
    /// sites reparses every one (all 123 of them took 4 s at a load average
    /// of 140).
    static func topLevelSites(in corpus: [CorpusSource]) -> [(file: Int, site: LiteralSite)] {
        corpus.indices.filter { corpus[$0].hasFileScopeStatement }.flatMap { index in
            sites(in: corpus[index])
                .filter { $0.isTopLevel && $0.isInFileScopeMacro == false }
                .map { (file: index, site: $0) }
        }
    }

    /// The literals of `source` the choice rules allow, in order.
    static func sites(in source: CorpusSource) -> [LiteralSite] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        return file.tree.tokens(viewMode: .sourceAccurate).compactMap { token in
            guard let found = change(of: token) else {
                return nil
            }
            let textOffset = token.positionAfterSkippingLeadingTrivia.utf8Offset
            let isTopLevel = isInFileScopeStatement(textOffset, items: file.tree.statements)
            guard isAllowed(token, isTopLevel: isTopLevel) else {
                return nil
            }
            let offset = textOffset + source.markLength
            let statement = fileScopeStatement(textOffset, items: file.tree.statements, isInClause: false)
            let isMacro = isInFileScopeMacro(textOffset, items: file.tree.statements)
            return LiteralSite(
                kind: found.kind,
                offset: offset,
                text: token.text,
                replacement: found.replacement,
                position: source.position(of: offset),
                isTopLevel: isTopLevel,
                isInFileScopeMacro: isMacro,
                isInFileScopeExpression: statement?.isExpression == true && isMacro == false,
                isInFileScopeClause: statement?.isInClause == true
            )
        }
    }

    /// What `token` changes to and its kind, when it is a literal P4.5
    /// changes: an integer or a float, a segment of a one-line string
    /// literal without `#`, or `true` or `false`.
    static func change(of token: TokenSyntax) -> (kind: LiteralSite.Kind, replacement: String)? {
        switch token.tokenKind {
        case .integerLiteral where token.parent?.is(IntegerLiteralExprSyntax.self) == true:
            return (.integer, token.text + "1")

        case .floatLiteral where token.parent?.is(FloatLiteralExprSyntax.self) == true:
            return (.float, token.text + "1")

        case .stringSegment:
            let literal = token.parent?.parent?.parent?.as(StringLiteralExprSyntax.self)
            guard let literal, literal.openingQuote.tokenKind == .stringQuote, literal.openingPounds == nil else {
                return nil
            }
            return (.string, token.text + "x")

        case .keyword(.true) where token.parent?.is(BooleanLiteralExprSyntax.self) == true:
            return (.boolean, "false")

        case .keyword(.false) where token.parent?.is(BooleanLiteralExprSyntax.self) == true:
            return (.boolean, "true")

        default:
            return nil
        }
    }

    /// Whether the choice rules allow `token`, a literal in a file-scope
    /// statement when `isTopLevel` is set: some body or that statement
    /// holds it, and no signature, attribute, `#if` condition or
    /// `#sourceLocation` does.
    static func isAllowed(_ token: TokenSyntax, isTopLevel: Bool) -> Bool {
        let offset = token.positionAfterSkippingLeadingTrivia.utf8Offset
        var inBody = false
        var node = token.parent
        while let current = node {
            if isExcluded(current, offset: offset) {
                return false
            }
            inBody = inBody || isBody(current)
            node = current.parent
        }
        return inBody || isTopLevel
    }

    /// Whether `node`, an ancestor of the literal at text offset `offset`,
    /// rules the literal out: a signature, an attribute, `#sourceLocation`,
    /// or an `#if` clause whose condition holds the literal.
    static func isExcluded(_ node: Syntax, offset: Int) -> Bool {
        if let clause = node.as(IfConfigClauseSyntax.self), let condition = clause.condition {
            return holds(Syntax(condition), offset: offset)
        }
        return node.is(AttributeSyntax.self)
            || node.is(FunctionSignatureSyntax.self)
            || node.is(FunctionParameterClauseSyntax.self)
            || node.is(ReturnClauseSyntax.self)
            || node.is(ClosureSignatureSyntax.self)
            || node.is(EnumCaseParameterClauseSyntax.self)
            || node.is(GenericParameterClauseSyntax.self)
            || node.is(GenericArgumentClauseSyntax.self)
            || node.is(GenericWhereClauseSyntax.self)
            || node.is(PoundSourceLocationSyntax.self)
    }

    /// Whether `node` is a body: the code block of a function, initialiser,
    /// deinitialiser or accessor, or the getter block of a subscript or a
    /// computed property.
    static func isBody(_ node: Syntax) -> Bool {
        if node.is(CodeBlockSyntax.self), let parent = node.parent {
            return parent.is(FunctionDeclSyntax.self)
                || parent.is(InitializerDeclSyntax.self)
                || parent.is(DeinitializerDeclSyntax.self)
                || parent.is(AccessorDeclSyntax.self)
        }
        if let block = node.as(AccessorBlockSyntax.self), case .getter = block.accessors, let parent = node.parent {
            return parent.is(SubscriptDeclSyntax.self) || parent.is(PatternBindingSyntax.self)
        }
        return false
    }

    /// Whether the text offset `offset` lies in a file-scope statement of
    /// `items`: an item that isn't a declaration, looking into the clauses
    /// of a file-scope `#if`.
    static func isInFileScopeStatement(_ offset: Int, items: CodeBlockItemListSyntax) -> Bool {
        guard let item = items.first(where: { holds(Syntax($0), offset: offset) }) else {
            return false
        }
        guard case .decl(let declaration) = item.item else {
            return true
        }
        guard let ifConfig = declaration.as(IfConfigDeclSyntax.self),
              let clause = ifConfig.clauses.first(where: { holds(Syntax($0), offset: offset) }),
              case .statements(let nested)? = clause.elements else {
            return false
        }
        return isInFileScopeStatement(offset, items: nested)
    }

    /// The file-scope statement of `items` that holds the text offset
    /// `offset`, looking into the clauses of a file-scope `#if`: whether it
    /// is an expression, not a loop, `if`, `guard` or other statement, and
    /// whether it lies in such a clause (`isInClause` says whether `items`
    /// are a clause's); nil when a declaration or nothing holds the offset.
    static func fileScopeStatement(
        _ offset: Int,
        items: CodeBlockItemListSyntax,
        isInClause: Bool
    ) -> (isExpression: Bool, isInClause: Bool)? {
        guard let item = items.first(where: { holds(Syntax($0), offset: offset) }) else {
            return nil
        }
        switch item.item {
        case .expr:
            return (isExpression: true, isInClause: isInClause)

        case .stmt:
            return (isExpression: false, isInClause: isInClause)

        case .decl(let declaration):
            guard let ifConfig = declaration.as(IfConfigDeclSyntax.self),
                  let clause = ifConfig.clauses.first(where: { holds(Syntax($0), offset: offset) }),
                  case .statements(let nested)? = clause.elements else {
                return nil
            }
            return fileScopeStatement(offset, items: nested, isInClause: true)
        }
    }

    /// Whether the text offset `offset` lies in a file-scope macro expansion
    /// written as a statement (`#warning(…)`, `#Preview { … }`), looking into
    /// the clauses of a file-scope `#if`: it expands to declarations, so the
    /// top-level code record neither holds it nor is made for it
    /// (`FunctionCollector.collectStatements`' doc).
    static func isInFileScopeMacro(_ offset: Int, items: CodeBlockItemListSyntax) -> Bool {
        guard let item = items.first(where: { holds(Syntax($0), offset: offset) }) else {
            return false
        }
        switch item.item {
        case .expr(let expression):
            return expression.is(MacroExpansionExprSyntax.self)

        case .stmt:
            return false

        case .decl(let declaration):
            guard let ifConfig = declaration.as(IfConfigDeclSyntax.self),
                  let clause = ifConfig.clauses.first(where: { holds(Syntax($0), offset: offset) }),
                  case .statements(let nested)? = clause.elements else {
                return false
            }
            return isInFileScopeMacro(offset, items: nested)
        }
    }

    /// Whether `node`'s text, trivia included, holds the text offset `offset`.
    static func holds(_ node: Syntax, offset: Int) -> Bool {
        node.position.utf8Offset <= offset && offset < node.endPosition.utf8Offset
    }

    /// `source`'s bytes with the literal at `site` changed.
    static func edited(_ source: CorpusSource, at site: LiteralSite) -> [UInt8] {
        let end = site.offset + site.text.utf8.count
        return Array(source.bytes[..<site.offset]) + Array(site.replacement.utf8) + Array(source.bytes[end...])
    }

    /// Whether `bytes`, `source`'s with the literal at `site` changed,
    /// parse to `source`'s shape with that one token's text changed: the
    /// same node kinds, and the same tokens but one, now the replacement.
    static func changesOnlyItsText(_ bytes: [UInt8], at site: LiteralSite, in source: CorpusSource) -> Bool {
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: source.path) else {
            return false
        }
        let shape = SyntaxShape(of: file.tree)
        guard shape.nodes == source.shape.nodes, shape.tokens.count == source.shape.tokens.count else {
            return false
        }
        let changed = zip(shape.tokens, source.shape.tokens).filter { $0 != $1 }
        return changed.count == 1 && changed.first?.0.text == site.replacement
    }

    /// The classes `literal` falls in, for P4.5's tally and the meta-test:
    /// its kind, whether it is on line 1, whether it is in a file-scope
    /// statement, and, for one other than a macro expansion, whether that
    /// is an expression or another statement and whether it lies in a
    /// file-scope `#if` clause.
    static func labels(of literal: LiteralCase) -> [String] {
        let site = literal.site
        var labels = [kindLabels[site.kind, default: "\(site.kind)"]]
        if site.position.line == 1 {
            labels.append(firstLine)
        }
        if site.isTopLevel {
            labels.append(topLevel)
        }
        if site.isTopLevel, site.isInFileScopeMacro == false {
            labels.append(site.isInFileScopeExpression ? topLevelExpression : topLevelStatement)
            if site.isInFileScopeClause {
                labels.append(topLevelClause)
            }
        }
        return labels.sorted()
    }
}
