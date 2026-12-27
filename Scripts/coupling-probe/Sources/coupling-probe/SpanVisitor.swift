//
//  SpanVisitor.swift
//  coupling-probe
//
//  Walks one tree and lists its spans. Every `#if` clause is walked: the
//  checker leaves out the ones the compiler skipped.
//

import SwiftSyntax

/// Collects the `Span`s of one tree.
final class SpanVisitor: SyntaxAnyVisitor {
    /// The spans found, in source order.
    private(set) var spans: [Span] = []
    /// The spans of statements.
    private let statements: StatementSpans
    /// The spans of expressions.
    private let expressions: ExpressionSpans
    /// The spans of declarations and closures.
    private let declarations: DeclarationSpans
    /// The spans of types and imports.
    private let types: TypeSpans
    /// The spans of functions and properties.
    private let members: MemberSpans
    /// Where names bound in functions and closures can be read.
    private let names: LocalNameSpans

    /// A visitor that places its spans with `places`.
    init(places: SpanPlaces) {
        statements = StatementSpans(places: places)
        expressions = ExpressionSpans(places: places)
        declarations = DeclarationSpans(places: places)
        types = TypeSpans(places: places)
        members = MemberSpans(places: places)
        names = LocalNameSpans(places: places)
        super.init(viewMode: .sourceAccurate)
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        spans += declarations.spans(of: node) + statements.spans(of: node) + expressions.spans(of: node)
        spans += types.spans(of: node) + members.spans(of: node) + names.spans(of: node)
        return .visitChildren
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
