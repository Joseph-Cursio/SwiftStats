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

        case .associatedTypeDecl(let declaration):
            [any(Syntax(declaration), called: declaration.name)]

        case .genericParameter(let parameter):
            // parameter < list < clause < type
            node.parent?.parent?.parent?.isProtocol(DeclGroupSyntax.self) == true
                ? [any(node, called: parameter.name)] : []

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
        let whole = places.span(.initialiser, declaration)
            .labelled(labels)
            .modified(modifiers(declaration.modifiers, of: declaration))
            .flagged(isConditional(declaration))
        let start = places.start(of: declaration)
        return [whole] + parameters.map { parameter($0).with(start) }
    }

    /// An initialiser's parameter. One that takes any number of values keeps
    /// closures in an array, so its type isn't a closure's.
    private func parameter(_ parameter: FunctionParameterSyntax) -> Span {
        let words = (parameter.defaultValue == nil ? [] : ["default"])
            + (parameter.isVariadic ? ["variadic", "kept"] : [])
        let span = places.span(.parameter, parameter).labelled(parameter.firstName.plainName)
        let read = typed(span, parameter.type, words: words.joined(separator: " "))
        return read.flagged(read.flag && parameter.isVariadic == false)
    }

    /// The alias that a generic or associated type, called `name`, is.
    private func any(_ node: Syntax, called name: TokenSyntax) -> Span {
        places.span(.typeAlias, node).labelled(name.plainName).modified("generic")
    }

    /// Whether a declaration, or a type around it, is in an `#if`.
    private func isConditional(_ declaration: some SyntaxProtocol) -> Bool {
        var around = declaration.parent
        while let node = around, node.is(IfConfigDeclSyntax.self) == false {
            around = node.parent
        }
        return around != nil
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
        return typed(span, alias.initializer.value, words: modifiers(alias.modifiers, of: alias))
            .labelled(alias.name.plainName)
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
        let attributes = declaration.attributes.compactMap { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
        }
        return places.span(.importedModule, declaration)
            .named(declaration.path.first?.name.plainName)
            .labelled(declaration.importKindSpecifier == nil ? nil : declaration.path.last?.name.plainName)
            .flagged(attributes.contains("_exported"))
            .modified(attributes.contains("testable") ? "testable" : "")
    }

    /// The modifiers of a declaration. One that doesn't say who can use it
    /// has what the extension it is in says.
    private func modifiers(_ own: DeclModifierListSyntax, of declaration: some SyntaxProtocol) -> String {
        let words = own.map(\.name.text)
        var around = declaration.parent
        while let node = around, node.isProtocol(DeclGroupSyntax.self) == false {
            around = node.parent
        }
        // In a private extension that is the file.
        let outer = around?.as(ExtensionDeclSyntax.self)?.modifiers
            .map { $0.name.text == "private" ? "fileprivate" : $0.name.text } ?? []
        let access = words.contains(where: Self.accessWords.contains) ? [] : outer
        return (words + access).joined(separator: " ")
    }

    /// `span` with what `type` says of a closure given for it, after the
    /// `words` it has already: flagged when it can only be called.
    private func typed(_ span: Span, _ type: TypeSyntax, words: String) -> Span {
        let written = WrittenType(type)
        return span
            .named(written.name)
            .flagged(written.onlyCalls)
            .counted(written.inputs)
            .given(written.onlyInput.map { $0 + ":" })
            .modified(([words] + written.words).filter { $0.isEmpty == false }.joined(separator: " "))
    }
}
