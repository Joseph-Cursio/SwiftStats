//
//  StoredClosures.swift
//  SwiftStatsCore
//
//  The closures in a file that types keep for later (PRD §7.8, issue 65):
//  each that is all of a property's initial value, or that is passed to an
//  initialiser of the type declaring it, as in `static let live = Client(
//  fetch: { … })`. One that ran shows the type in use. A closure called
//  where it is written, or passed to anything else, may run while the
//  instance is built, and so may one passed to an initialiser of a type
//  that has one, in whichever file or from a superclass, taking a closure it
//  can't keep (one not `@escaping`) for the same label (`ClosureCallers`). A
//  first trailing closure shows no label, so for it any label counts.
//

import SwiftSyntax

/// Finds the closures of one file that types keep.
final class StoredClosures: SyntaxVisitor {
    /// Where each starts.
    private var starts: Set<SourcePosition> = []
    /// The name of the file's module.
    private let module: String
    /// The initialisers that may call a closure passed to them.
    private let callers: ClosureCallers
    /// The file being walked.
    private let context: FileContext

    /// Creates a collector for the file described by `context`, where the
    /// initialisers of `callers` may call a closure passed to them.
    private init(context: FileContext, callers: ClosureCallers) {
        module = C99Identifier.moduleName(of: context.module)
        self.context = context
        self.callers = callers
        super.init(viewMode: .sourceAccurate)
    }

    /// Where the closures types keep start in `file`, of target `module`,
    /// where the initialisers of `callers` may call one passed to them.
    static func starts(in file: ParsedFile, module: String, callers: ClosureCallers) -> Set<SourcePosition> {
        let described = SourceDecoding.context(
            of: file,
            module: module,
            isTestTarget: false,
            testCaseClasses: [],
            typeAccess: SourceDecoding.typeAccess(of: [])
        )
        let collector = StoredClosures(context: described, callers: callers)
        collector.walk(file.tree)
        return collector.starts
    }

    /// Whether `call` is of an initialiser of the type whose written name
    /// must end `allowed`, or of `Self`.
    private static func isInitializer(_ call: FunctionCallExprSyntax, ofTypeAt allowed: [String]) -> Bool {
        var called = call.calledExpression
        if let member = called.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`) {
            guard let base = member.base else {
                return declaredType(of: call).map { names($0, typeAt: allowed) } == true
            }
            called = base
        }
        let written = CallReferenceBuilder.path(of: called)
        return called.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.Self)
            || (written.isEmpty == false && TypePathMatch.isSuffix(written, of: allowed))
    }

    /// Whether `type`, or what it is an optional of, is the type whose
    /// written name must end `allowed`, or `Self`.
    private static func names(_ type: TypeSyntax, typeAt allowed: [String]) -> Bool {
        let wrapped = type.as(OptionalTypeSyntax.self)?.wrappedType
            ?? type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self)?.wrappedType ?? type
        let written = CallReferenceBuilder.path(of: wrapped)
        return wrapped.as(IdentifierTypeSyntax.self)?.name.tokenKind == .keyword(.Self)
            || (written.isEmpty == false && TypePathMatch.isSuffix(written, of: allowed))
    }

    /// The type written for the property whose whole initial value `call`
    /// is; nil when there is none.
    private static func declaredType(of call: FunctionCallExprSyntax) -> TypeSyntax? {
        let binding = unwrapped(ExprSyntax(call)).parent?.as(InitializerClauseSyntax.self)?.parent
        return binding?.as(PatternBindingSyntax.self)?.typeAnnotation?.type
    }

    /// `expression` with the parentheses around it.
    private static func unwrapped(_ expression: ExprSyntax) -> ExprSyntax {
        // expression < element < list < tuple
        guard let element = expression.parent?.as(LabeledExprSyntax.self), element.label == nil,
              let tuple = element.parent?.parent?.as(TupleExprSyntax.self), tuple.elements.count == 1 else {
            return expression
        }
        return unwrapped(ExprSyntax(tuple))
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        if isKept(node) {
            starts.insert(context.position(context.converter.location(for: node.positionAfterSkippingLeadingTrivia)))
        }
        return .visitChildren
    }

    /// Whether `closure` is an initial value, or an argument of its type's
    /// own initialiser that `callers` don't call.
    private func isKept(_ closure: ClosureExprSyntax) -> Bool {
        guard let parent = Self.unwrapped(ExprSyntax(closure)).parent else {
            return false
        }
        if parent.is(InitializerClauseSyntax.self) {
            return true
        }
        let isTrailing = parent.as(FunctionCallExprSyntax.self)?.trailingClosure?.id == closure.id
        guard isTrailing || parent.is(LabeledExprSyntax.self) || parent.is(MultipleTrailingClosureElementSyntax.self),
              let call = (isTrailing ? parent : parent.parent?.parent)?.as(FunctionCallExprSyntax.self) else {
            return false
        }
        let path = ClosureCallers.typePath(around: Syntax(call), in: module)
        let label = parent.as(LabeledExprSyntax.self)?.label
            ?? parent.as(MultipleTrailingClosureElementSyntax.self)?.label
        guard path.isEmpty == false, Self.isInitializer(call, ofTypeAt: [module] + path) else {
            return false
        }
        return isTrailing
            ? callers.mayCallTrailing(of: Syntax(call), in: context.file) == false
            : callers.mayCall(argumentLabelled: label, of: Syntax(call), in: context.file) == false
    }

    deinit {
        // Nothing to release: the collector holds only value types.
    }
}
