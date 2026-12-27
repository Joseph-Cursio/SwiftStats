//
//  MemberSpans.swift
//  coupling-probe
//
//  The spans that say what a call can mean: the functions, the getters that
//  throw, and the stored properties, which are the parameters of the
//  initialiser a struct has when it declares none.
//

import SwiftSyntax

/// Lists the spans one node of a function or property makes.
struct MemberSpans {
    /// Where things are.
    let places: SpanPlaces

    /// The spans `node` makes itself, not those of the nodes in it.
    func spans(of node: Syntax) -> [Span] {
        switch node.as(SyntaxEnum.self) {
        case .functionDecl(let function):
            [declared(function)]

        case .accessorDecl(let accessor):
            throwingGetter(accessor)

        case .variableDecl(let variable):
            stored(variable)

        default:
            []
        }
    }

    /// A function, or for one in another function the block that can call it.
    private func declared(_ function: FunctionDeclSyntax) -> Span {
        var around = function.parent
        while let node = around, node.is(IfConfigDeclSyntax.self) || node.is(IfConfigClauseSyntax.self)
            || node.is(CodeBlockItemSyntax.self) || isInIfConfig(node) {
            around = node.parent
        }
        guard let block = around, block.is(CodeBlockItemListSyntax.self),
              block.parent?.is(SourceFileSyntax.self) == false else {
            return described(function, places.span(.function, function))
        }
        return described(function, places.span(.function, block)).flagged(true)
    }

    /// The span of `function` with its name and what it takes.
    private func described(_ function: FunctionDeclSyntax, _ span: Span) -> Span {
        let labels = function.signature.parameterClause.parameters.map { parameter in
            parameter.firstName.plainName + (parameter.defaultValue == nil && parameter.isVariadic == false ? "" : "=")
                + (parameter.isVariadic ? "*" : "") + "/" + WrittenType(parameter.type).short + ":"
        }
        return span
            .named(function.name.plainName)
            .given(labels.joined())
            .modified(function.signature.effectSpecifiers?.throwsClause == nil ? "" : "throws")
    }

    /// Whether `node` is the statements of an `#if`'s clause.
    private func isInIfConfig(_ node: Syntax) -> Bool {
        node.is(CodeBlockItemListSyntax.self) && node.parent?.is(IfConfigClauseSyntax.self) == true
    }

    /// A property's getter when it can throw.
    private func throwingGetter(_ accessor: AccessorDeclSyntax) -> [Span] {
        let binding = accessor.parent?.parent?.parent?.as(PatternBindingSyntax.self)
        guard accessor.accessorSpecifier.tokenKind == .keyword(.get),
              accessor.effectSpecifiers?.throwsClause != nil,
              let property = binding?.pattern.as(IdentifierPatternSyntax.self) else {
            return []
        }
        let type = binding?.typeAnnotation.map { WrittenType($0.type) }
        return [
            places
                .span(.throwingGetter, accessor)
                .named(property.identifier.plainName)
                .labelled(type?.name)
                .modified((type?.words ?? []).joined(separator: " "))
                .counted(type?.count)
        ]
    }

    /// The properties of a type that an initialiser Swift makes can set.
    private func stored(_ variable: VariableDeclSyntax) -> [Span] {
        let words = variable.modifiers.map(\.name.text)
        guard variable.parent?.is(MemberBlockItemSyntax.self) == true,
              ["static", "class", "lazy"].contains(where: words.contains) == false else {
            return []
        }
        let isConstant = variable.bindingSpecifier.tokenKind == .keyword(.let)
        let bindings = Array(variable.bindings)
        return bindings.enumerated().compactMap { index, binding in
            guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.plainName,
                  isStored(binding), isConstant == false || binding.initializer == nil else {
                return nil
            }
            // `var a, b: Int` gives both the type.
            let type = bindings[index...].lazy.compactMap(\.typeAnnotation).first?.type
            let isOptional = type?.is(OptionalTypeSyntax.self) == true
                || type?.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) == true
            // A wrapper may have a value of its own.
            let hasDefault = binding.initializer != nil || isOptional || variable.attributes.isEmpty == false
            let hasBuilder = variable.attributes.contains { element in
                element.as(AttributeSyntax.self)?.attributeName.trimmedDescription.hasSuffix("Builder") == true
            }
            let written = type.map(WrittenType.init)
            let more = (hasDefault && isConstant == false ? ["default"] : []) + (hasBuilder ? ["builder"] : [])
            return places
                .span(.storedProperty, binding)
                .named(written?.name)
                .labelled(name)
                .counted(written?.inputs)
                .given(written?.onlyInput.map { $0 + ":" })
                .modified(((written?.words ?? []) + more).joined(separator: " "))
        }
    }

    /// Whether a property has no getter of its own.
    private func isStored(_ binding: PatternBindingSyntax) -> Bool {
        switch binding.accessorBlock?.accessors {
        case nil:
            true

        case .getter:
            false

        case .accessors(let accessors):
            accessors.allSatisfy { accessor in
                [.keyword(.willSet), .keyword(.didSet)].contains(accessor.accessorSpecifier.tokenKind)
            }
        }
    }
}

extension FunctionParameterSyntax {
    /// Whether it takes any number of arguments: `...` or a pack.
    var isVariadic: Bool { ellipsis != nil || type.is(PackExpansionTypeSyntax.self) }
}
