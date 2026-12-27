//
//  ThrowingGetters.swift
//  SwiftStatsCore
//
//  The names of a package's properties whose getter can throw, a protocol's
//  among them (PRD §7.8, issue 65). The compiler's coverage doesn't see the
//  error of one, so a crash marker after a read of one under a `try` may
//  not have run (`UncountedErrors`). Such a property may hold a closure that
//  can throw too: a call of it then looks to the coverage like the call of a
//  throwing function with that name, so what it takes is kept, to tell them
//  apart by.
//

import SwiftSyntax

/// Finds the properties whose getter can throw.
final class ThrowingGetters: SyntaxVisitor {
    /// The properties by name, without backticks, each with what a call of
    /// its value takes if that can throw; of several with one name, each's.
    typealias Names = [String: Set<Arguments>]

    /// What a call writes of something that can throw when called.
    enum Arguments: Hashable, Sendable {
        /// Anything: a type's `callAsFunction`, or a closure that takes any
        /// number.
        case any
        /// This many, with no labels: a closure's.
        case unlabelled(Int)

        /// Whether `call` can be one that writes these.
        func fit(_ call: FunctionCallExprSyntax) -> Bool {
            guard case .unlabelled(let count) = self else {
                return true
            }
            let trailing = call.trailingClosure == nil ? 0 : 1
            return call.additionalTrailingClosures.isEmpty && call.arguments.allSatisfy { $0.label == nil }
                && call.arguments.count + trailing == count
        }
    }

    /// The function's name that a call of a type's value calls.
    private static let calledValue = "callAsFunction"

    /// The type of each property found, by name.
    private var types: [String: [TypeSyntax?]] = [:]
    /// What each typealias names, by its own name.
    private var aliases: [String: [TypeSyntax]] = [:]
    /// The names of the types, generic parameters and associated types that
    /// are declared, protocols too.
    private var declared: Set<String> = []
    /// The names of the protocols.
    private var protocols: Set<String> = []
    /// The types whose values can throw when called, by the names they are
    /// declared or extended with. Which properties have one of them isn't
    /// looked for, as a type may have the function from a superclass or a
    /// protocol: it can be any whose type is no function's (`canBeCalled`).
    private var callable: Set<String> = []
    /// Whether `callable` has only types that the package declares, none of
    /// them a protocol, so that no other package's best known type is one.
    private var isOwn: Bool {
        callable.isSubset(of: declared.subtracting(protocols))
    }

    /// Those that `files` declare.
    static func names(in files: [ParsedFile]) -> Names {
        let finder = ThrowingGetters(viewMode: .sourceAccurate)
        for file in files {
            finder.walk(file.tree)
        }
        return finder.types.mapValues { types in
            types.compactMap(\.self).reduce(into: []) { $0.formUnion(finder.arguments(calling: $1)) }
        }
    }

    /// What a call of a value of `type` takes, if it can throw, read through
    /// the package's typealiases by their simple names, after those
    /// `followed`; a name that several declare may mean any of them.
    private func arguments(calling type: TypeSyntax, following followed: Set<String> = []) -> Set<Arguments> {
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return arguments(calling: only.type, following: followed)
        }
        if let base = type.as(AttributedTypeSyntax.self)?.baseType
            ?? type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self)?.wrappedType {
            return arguments(calling: base, following: followed)
        }
        guard type.is(OptionalTypeSyntax.self) == false else {
            return canBeCalled(type) ? [.any] : []
        }
        if let function = type.as(FunctionTypeSyntax.self) {
            guard function.effectSpecifiers?.throwsClause != nil else {
                return []
            }
            let takesAny = function.parameters.contains { one in
                one.ellipsis != nil || one.type.is(PackExpansionTypeSyntax.self)
            }
            return [takesAny ? .any : .unlabelled(function.parameters.count)]
        }
        let name = CallReferenceBuilder.path(of: type).last
        guard let name, let named = aliases[name], followed.contains(name) == false else {
            return canBeCalled(type) ? [.any] : []
        }
        // It may be the name of a type that is declared elsewhere too.
        let ofType: Set<Arguments> = declared.contains(name) && callable.isEmpty == false ? [.any] : []
        return named.reduce(into: ofType) { $0.formUnion(arguments(calling: $1, following: followed.union([name]))) }
    }

    /// Whether a value of `type`, no function's, may throw when called. An
    /// optional's, a collection's or one of the best known types' (`Data`)
    /// can only when the package gives the function to other packages' types
    /// or to a protocol, which they may conform to.
    private func canBeCalled(_ type: TypeSyntax) -> Bool {
        let isDeclared = CallReferenceBuilder.path(of: type).last.map(declared.contains) == true
        let isPlain = type.is(OptionalTypeSyntax.self) || (ClosureTypes.isPlain(type) && isDeclared == false)
        return callable.isEmpty == false && (isPlain && isOwn) == false
    }

    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        // accessor < list < block < binding
        if node.effectSpecifiers?.throwsClause != nil,
           let binding = node.parent?.parent?.parent?.as(PatternBindingSyntax.self),
           let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier {
            types[CallSignature.name(of: name), default: []].append(binding.typeAnnotation?.type)
        }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        aliases[CallSignature.name(of: node.name), default: []].append(node.initializer.value)
        return .skipChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.signature.effectSpecifiers?.throwsClause != nil, CallSignature.name(of: node.name) == Self.calledValue {
            callable.insert(ClosureCallers.typePath(around: Syntax(node), in: "").last ?? "")
        }
        return .visitChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        protocols.insert(CallSignature.name(of: node.name))
        return declare(node.name)
    }

    override func visit(_ node: GenericParameterSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node.name)
    }

    /// Adds `name`, that of a type.
    private func declare(_ name: TokenSyntax) -> SyntaxVisitorContinueKind {
        declared.insert(CallSignature.name(of: name))
        return .visitChildren
    }

    deinit {
        // Nothing to release: the finder holds only value types.
    }
}
