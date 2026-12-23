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
//  that has one taking a closure it can't keep (one not `@escaping`), as
//  far as the file shows.
//

import SwiftSyntax

/// Finds the closures of one file that types keep.
final class StoredClosures: SyntaxVisitor {
    /// Finds the types with an initialiser taking a closure it can't keep.
    private final class Callers: SyntaxVisitor {
        /// The types' names, as `typeName` gives them.
        private(set) var types: Set<String> = []

        /// Whether `type` is a function's, neither optional nor marked
        /// `@escaping`.
        private static func isNonEscaping(_ type: TypeSyntax) -> Bool {
            guard let attributed = type.as(AttributedTypeSyntax.self) else {
                return type.is(FunctionTypeSyntax.self)
            }
            let isEscaping = attributed.attributes.contains { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "escaping"
            }
            return isEscaping == false && attributed.baseType.is(FunctionTypeSyntax.self)
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            if node.signature.parameterClause.parameters.contains(where: { Self.isNonEscaping($0.type) }),
               let name = StoredClosures.typeName(around: Syntax(node)) {
                types.insert(name)
            }
            return .skipChildren
        }

        deinit {
            // Nothing to release: the collector holds only value types.
        }
    }

    /// Where each starts.
    private var starts: Set<SourcePosition> = []
    /// The types with an initialiser that may call a closure passed to it.
    private let callers: Set<String>
    /// The file being walked.
    private let context: FileContext

    /// Creates a collector for the file described by `context`, where the
    /// initialisers of `callers` may call a closure passed to them.
    private init(context: FileContext, callers: Set<String>) {
        self.context = context
        self.callers = callers
        super.init(viewMode: .sourceAccurate)
    }

    /// Where the closures types keep start in `file`, of target `module`.
    static func starts(in file: ParsedFile, module: String) -> Set<SourcePosition> {
        let described = SourceDecoding.context(
            of: file,
            module: module,
            isTestTarget: false,
            testCaseClasses: [],
            typeAccess: SourceDecoding.typeAccess(of: [])
        )
        let initializers = Callers(viewMode: .sourceAccurate)
        initializers.walk(file.tree)
        let collector = StoredClosures(context: described, callers: initializers.types)
        collector.walk(file.tree)
        return collector.starts
    }

    /// Whether `call` is of an initialiser of the type declaring it.
    private static func isOwnInitializer(_ call: FunctionCallExprSyntax) -> Bool {
        var called = call.calledExpression
        if let member = called.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`) {
            guard let base = member.base else {
                return names(declaredType(of: call), typeAround: Syntax(call))
            }
            called = base
        }
        if let generic = called.as(GenericSpecializationExprSyntax.self) {
            called = generic.expression
        }
        guard let name = called.as(DeclReferenceExprSyntax.self)?.baseName else {
            return false
        }
        return names(name, typeAround: Syntax(call))
    }

    /// Whether `name` is of the type declaring `node`, or `Self`.
    private static func names(_ name: TokenSyntax?, typeAround node: Syntax) -> Bool {
        guard let name else {
            return false
        }
        return name.tokenKind == .keyword(.Self) || name.text == typeName(around: node)
    }

    /// The type written for the property whose whole initial value `call`
    /// is; nil when there is none, or it isn't a plain name.
    private static func declaredType(of call: FunctionCallExprSyntax) -> TokenSyntax? {
        let binding = call.parent?.as(InitializerClauseSyntax.self)?.parent?.as(PatternBindingSyntax.self)
        return binding?.typeAnnotation?.type.as(IdentifierTypeSyntax.self)?.name
    }

    /// The name of the innermost type or extension around `node`, without
    /// the types that one is in; nil outside any.
    static func typeName(around node: Syntax) -> String? {
        var current = node.parent
        while let ancestor = current {
            if let extended = ancestor.as(ExtensionDeclSyntax.self)?.extendedType {
                return extended.as(MemberTypeSyntax.self)?.name.text
                    ?? extended.as(IdentifierTypeSyntax.self)?.name.text
            }
            if ancestor.isProtocol(DeclGroupSyntax.self) {
                return ancestor.asProtocol(NamedDeclSyntax.self)?.name.text
            }
            current = ancestor.parent
        }
        return nil
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        if isKept(node) {
            starts.insert(context.position(context.converter.location(for: node.positionAfterSkippingLeadingTrivia)))
        }
        return .visitChildren
    }

    /// Whether `closure` is an initial value or an argument of its type's
    /// own initialiser.
    private func isKept(_ closure: ClosureExprSyntax) -> Bool {
        guard let parent = closure.parent else {
            return false
        }
        if parent.is(InitializerClauseSyntax.self) {
            return true
        }
        let isTrailing = parent.as(FunctionCallExprSyntax.self)?.trailingClosure?.id == closure.id
        guard isTrailing || parent.is(LabeledExprSyntax.self) || parent.is(MultipleTrailingClosureElementSyntax.self),
              let call = (isTrailing ? parent : parent.parent?.parent)?.as(FunctionCallExprSyntax.self),
              Self.isOwnInitializer(call) else {
            return false
        }
        return Self.typeName(around: Syntax(call)).map(callers.contains) == false
    }

    deinit {
        // Nothing to release: the collector holds only value types.
    }
}
