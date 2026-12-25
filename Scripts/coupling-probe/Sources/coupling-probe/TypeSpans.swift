//
//  TypeSpans.swift
//  coupling-probe
//
//  The spans that say what an initialiser can do with a closure: the
//  initialisers and their parameters, the type aliases a parameter's type
//  can be written with, the classes that inherit initialisers, and the
//  modules a file imports.
//

import SwiftSyntax

/// Lists the spans one node of a type or import makes.
struct TypeSpans {
    /// The words that say who can use a declaration.
    private static let accessWords: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]

    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .initializerDecl(let declaration):
            initialiser(declaration)

        case .typeAliasDecl(let alias):
            [aliased(alias)]

        case .classDecl(let declaration):
            [subclass(declaration)]

        case .importDecl(let declaration):
            [imported(declaration)]

        case .memberBlock:
            [places.span(.typeBody, node)]

        default:
            []
        }
    }

    /// An initialiser and its parameters.
    private func initialiser(_ declaration: InitializerDeclSyntax) -> [Span] {
        let parameters = declaration.signature.parameterClause.parameters
        let labels = parameters.map { $0.firstName.plainName + ":" }.joined()
        let generics = declaration.genericParameterClause?.parameters.map(\.name.plainName) ?? []
        let whole = places.span(.initialiser, declaration)
            .labelled(labels)
            .modified(modifiers(declaration.modifiers, of: declaration))
        let start = places.start(of: declaration)
        return [whole] + parameters.map { parameter($0, generics: generics).with(start) }
    }

    /// An initialiser's parameter. One that takes any number of values keeps
    /// closures in an array, so its type isn't a closure's, and nor is one
    /// of the initialiser's own generic types.
    private func parameter(_ parameter: FunctionParameterSyntax, generics: [String]) -> Span {
        let span = places.span(.parameter, parameter).labelled(parameter.firstName.plainName)
        let name = parameter.type.as(IdentifierTypeSyntax.self)?.name.plainName ?? ""
        let isSingle = parameter.ellipsis == nil && generics.contains(name) == false
        return isSingle ? typed(span, parameter.type) : span
    }

    /// A type alias; one in a function or closure reaches from there to its
    /// block's end.
    private func aliased(_ alias: TypeAliasDeclSyntax) -> Span {
        let block = block(around: Syntax(alias))
        let isLocal = block.map { $0.parent?.is(SourceFileSyntax.self) == false } ?? false
        let end = isLocal ? block?.endPositionBeforeTrailingTrivia : nil
        let span = places.span(
            isLocal ? .localAlias : .typeAlias,
            from: alias.positionAfterSkippingLeadingTrivia,
            to: end ?? alias.endPositionBeforeTrailingTrivia
        )
        return typed(span, alias.initializer.value)
            .labelled(alias.name.plainName)
            .modified(modifiers(alias.modifiers, of: alias))
    }

    /// The statements `declaration` is one of, those around an `#if` when it
    /// is in one; nil for a type's member.
    private func block(around declaration: Syntax) -> Syntax? {
        guard let item = declaration.parent, item.is(CodeBlockItemSyntax.self), let list = item.parent else {
            return nil
        }
        if let conditional = list.parent?.as(IfConfigClauseSyntax.self)?.parent?.parent {
            return block(around: conditional)
        }
        return list
    }

    /// A class and the first type it inherits, which is its superclass when
    /// it has one.
    private func subclass(_ declaration: ClassDeclSyntax) -> Span {
        let first = declaration.inheritanceClause?.inheritedTypes.first?.type
        return places.span(.subclass, declaration)
            .labelled(declaration.name.plainName)
            .named(first?.trimmedDescription)
    }

    /// An import and the module it names.
    private func imported(_ declaration: ImportDeclSyntax) -> Span {
        let isPassedOn = declaration.attributes.contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "_exported"
        }
        return places.span(.importedModule, declaration)
            .named(declaration.path.first?.name.plainName)
            .labelled(declaration.importKindSpecifier == nil ? nil : declaration.path.last?.name.plainName)
            .flagged(isPassedOn)
    }

    /// The modifiers of a declaration. One that doesn't say who can use it
    /// has what the extension it is in says.
    private func modifiers(_ own: DeclModifierListSyntax, of declaration: some SyntaxProtocol) -> String {
        let words = own.map(\.name.text)
        var around = declaration.parent
        while let node = around, node.isProtocol(DeclGroupSyntax.self) == false {
            around = node.parent
        }
        let outer = around?.as(ExtensionDeclSyntax.self)?.modifiers.map(\.name.text) ?? []
        let access = words.contains(where: Self.accessWords.contains) ? [] : outer
        return (words + access).joined(separator: " ")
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
