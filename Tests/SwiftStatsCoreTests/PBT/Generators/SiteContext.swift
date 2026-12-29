//
//  SiteContext.swift
//  SwiftStatsCoreTests
//
//  The places `SiteSnippetGen` writes a mention of a type at.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

/// A kind of place a type is mentioned at.
enum SiteContext: Sendable, Hashable, CaseIterable {
    /// The base of a nested typealias in an expression.
    case aliasBase
    /// An enum case pattern whose base is a typealias.
    case aliasCasePattern
    /// A plain type annotation.
    case annotation
    /// An attribute's argument.
    case attributeArgument
    /// An attribute inside an extension's head, a default value or another
    /// attribute's arguments.
    case attributeInside
    /// An attribute's name alone, by what carries it.
    case attributeName
    /// An attribute's name that has arguments.
    case attributeNameArguments
    /// A generic argument of an attribute's name, and a qualified name.
    case attributeNameParts
    /// A default value of an enum case's parameter.
    case caseDefault
    /// An enum case pattern, filed at the base and again at the case name.
    case casePattern
    /// An expression chain ended by a static member.
    case chainToStatic
    /// The base of a member at which the index files only the constructor.
    case constructorOnly
    /// The base of an explicit initialiser.
    case explicitInit
    /// The base of an expression's member that is a package type.
    case expressionBase
    /// An expression chain's middle part.
    case expressionChain
    /// An extension's members and its inheritance clause.
    case extensionBody
    /// An enum case pattern whose base has generic arguments.
    case genericCasePattern
    /// A generic argument of an extension's extended type.
    case headArgument
    /// An extension's `where` clause, and another declaration's.
    case headWhere
    /// A module selector's module.
    case moduleSelector
    /// A mention with no token.
    case notFound
    /// A default value of a function's, an initialiser's or a subscript's
    /// parameter.
    case parameterDefault
    /// An enum case pattern whose case name follows a module selector.
    case selectedCasePattern
    /// The base of a static member, of a static call, and of `.Type`.
    case staticBase
    /// The base of a member type.
    case typeBase
    /// A type chain's middle part and its last.
    case typeChain
}
