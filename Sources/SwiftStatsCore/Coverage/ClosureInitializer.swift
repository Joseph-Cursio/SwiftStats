//
//  ClosureInitializer.swift
//  SwiftStatsCore
//
//  An initialiser of one of the package's types, for `ClosureCallers`: one
//  that is declared, or the memberwise one that a struct declaring none has.
//

import SwiftSyntax

/// An initialiser.
struct ClosureInitializer {
    /// A parameter as written.
    struct Parameter {
        /// Its label; nil for none.
        let label: String?
        /// Its type; nil when none is written.
        let type: TypeSyntax?
        /// Whether a call may leave it out.
        let isOptional: Bool
        /// Whether it takes any number of arguments.
        let isVariadic: Bool
        /// Whether it is a property's, which keeps a closure of its type.
        let isProperty: Bool
        /// What it takes when its type isn't seen to be a function's; nil for
        /// no closure.
        let fallback: ClosureType?
    }

    /// What it is declared by, a struct for a memberwise one.
    let node: Syntax
    /// Its parameters.
    let parameters: [Parameter]
    /// Where it can be used.
    let visibility: DeclarationVisibility
    /// How often it ran; nil when not known.
    let runs: Int64?

    /// Whether only its own type can use it: a subclass inherits none.
    var isPrivate: Bool {
        has(.private)
    }

    /// Whether it is written `convenience`.
    var isConvenience: Bool {
        has(.convenience)
    }

    /// Whether it overrides a superclass's, as far as it says: one that
    /// is `required` there needs no `override`.
    var isOverriding: Bool {
        has(.override) || has(.required)
    }

    /// Whether it is a class's designated one, and surely there: one in an
    /// `#if` is when it is known how often it ran.
    var isDesignated: Bool {
        isConvenience == false && (runs != nil || Self.isConditional(node) == false)
    }

    /// Its parameters' labels, nil for one without.
    var labels: [String?] {
        parameters.map(\.label)
    }

    /// The initialiser `node`, declared in `file`, which ran `runs` times;
    /// nil when not known.
    init(_ node: InitializerDeclSyntax, in file: ScopedFile, runs: Int64?) {
        self.node = Syntax(node)
        self.runs = runs
        visibility = DeclarationVisibility(of: Syntax(node), in: file)
        parameters = node.signature.parameterClause.parameters.map { parameter in
            // A parameter pack takes any number too.
            let isVariadic = parameter.ellipsis != nil || parameter.type.is(PackExpansionTypeSyntax.self)
            return Parameter(
                label: ClosureArgument.label(parameter.firstName),
                type: parameter.type,
                isOptional: parameter.defaultValue != nil || isVariadic,
                isVariadic: isVariadic,
                isProperty: false,
                fallback: nil
            )
        }
    }

    /// The memberwise initialiser of the struct `node`, in `file`. Only the
    /// file can use one that must be given a property only it can use.
    init(memberwiseOf node: StructDeclSyntax, in file: ScopedFile) {
        let properties = MemberwiseProperty.all(in: node)
        let levels = properties.filter { $0.parameter.isOptional == false }.map(\.level)
        self.node = Syntax(node)
        runs = nil
        visibility = DeclarationVisibility(file: file, level: min(levels.min() ?? .internal, .internal))
        parameters = properties.map(\.parameter)
    }

    /// Whether `node` is in an `#if`, so it may not be there.
    static func isConditional(_ node: Syntax) -> Bool {
        var current = node.parent
        while let ancestor = current {
            if ancestor.is(IfConfigClauseSyntax.self) {
                return true
            }
            current = ancestor.parent
        }
        return false
    }

    /// Whether it is written `keyword`.
    private func has(_ keyword: Keyword) -> Bool {
        node.as(InitializerDeclSyntax.self)?.modifiers.contains { $0.name.tokenKind == .keyword(keyword) } == true
    }
}
