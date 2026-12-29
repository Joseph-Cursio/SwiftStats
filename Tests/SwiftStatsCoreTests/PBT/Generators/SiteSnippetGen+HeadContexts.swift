//
//  SiteSnippetGen+HeadContexts.swift
//  SwiftStatsCoreTests
//
//  The table of site contexts: attributes and extensions.
//  `SiteSnippetGen+Contexts.swift` says how to read a row.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//
//  Left open by the words, so unmarked here: an extended type's own name
//  (`Boxed` in `extension Boxed<Shop>`). §5.3 says it isn't an extension
//  head and that its occurrence is the `extendedBy` container.
//

@testable import SwiftStatsCore

/// The contexts of attributes and extensions.
extension SiteSnippetGen {
    /// Attributes: names, by what carries them, their parts and arguments.
    static let attributes = attributeNames + attributeParts + attributeArguments

    /// A name alone, on each thing that can carry an attribute.
    private static let attributeNames: [SiteSnippet] = [
        SiteSnippet(.attributeName, "@LineBuilder var row~:~Int", [.type("LineBuilder", .attributeName)]),
        SiteSnippet(.attributeName, "@Desk func open^(~)~{~}", [.type("Desk", .attributeName)]),
        SiteSnippet(.attributeName, "@Desk struct Host~{~}", [.type("Desk", .attributeName)]),
        SiteSnippet(
            .attributeName,
            "func open^(~@Desk row~:~Shop~)~{~}",
            [.type("Desk", .attributeName), .type("Shop", .plain)]
        ),
        SiteSnippet(.attributeName, "var row~:~Int~{~@Desk get~{~1~}~}", [.type("Desk", .attributeName)]),
        SiteSnippet(.attributeName, "let row = {~@Desk in 1~}", [.type("Desk", .attributeName)]),
        SiteSnippet(
            .attributeName,
            "let row~:~@Desk (~Shop~) -> Void",
            [.type("Desk", .attributeName), .type("Shop", .plain)]
        )
    ]

    /// Names with arguments, with generic arguments, and qualified ones.
    private static let attributeParts: [SiteSnippet] = [
        SiteSnippet(.attributeNameArguments, "@Tagged(~1~) var row~:~Int", [.type("Tagged", .attributeName)]),
        SiteSnippet(
            .attributeNameParts,
            "@Boxed<~Tag~> var row~:~Int",
            [.type("Boxed", .attributeName), .type("Tag", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Boxed<~Tag~>(~1~) var row~:~Int",
            [.type("Boxed", .attributeName), .type("Tag", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Space~.Inner var row~:~Int",
            [.type("Space", .qualifier), .type("Inner", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Space~.Inner(~1~) var row~:~Int",
            [.type("Space", .qualifier), .type("Inner", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Space~.Middle~.Inner var row~:~Int",
            [.type("Space", .qualifier), .type("Middle", .qualifier), .type("Inner", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Space~.Boxed<~Tag~> var row~:~Int",
            [.type("Space", .qualifier), .type("Boxed", .attributeName), .type("Tag", .attributeName)]
        ),
        SiteSnippet(
            .attributeNameParts,
            "@Boxed<~Space~.Inner~> var row~:~Int",
            [.type("Boxed", .attributeName), .type("Space", .qualifier), .type("Inner", .attributeName)]
        )
    ]

    /// Arguments, and attributes inside another attribute's arguments or a
    /// default value: a signature, the attribute's name too.
    private static let attributeArguments: [SiteSnippet] = [
        SiteSnippet(
            .attributeArgument,
            "@Tagged(~Shop~.self~) var row~:~Int",
            [.type("Tagged", .attributeName), .type("Shop", .signature)]
        ),
        SiteSnippet(
            .attributeArgument,
            "@Tagged(~row~:~Outer~.Inner^(~)~) func open^(~)~{~}",
            [
                .type("Tagged", .attributeName), .type("Outer", .qualifier), .type("Inner", .signature),
                .constructor(at: "Inner")
            ]
        ),
        SiteSnippet(
            .attributeArgument,
            "@Boxed<~Tag~>(~Shop~.shared~) var row~:~Desk",
            [
                .type("Boxed", .attributeName), .type("Tag", .attributeName), .type("Shop", .signature),
                .member("shared"), .type("Desk", .plain)
            ]
        ),
        SiteSnippet(
            .attributeInside,
            "@Tagged(~{~@Desk in 1~}~) var row~:~Int",
            [.type("Tagged", .attributeName), .type("Desk", .signature)]
        ),
        SiteSnippet(
            .attributeInside,
            "func open^(~row~:~Int = {~@Desk in 1~}^(~)~)~{~}",
            [.type("Desk", .signature)]
        ),
        SiteSnippet(
            .attributeInside,
            "func open^(~row~:~Int = {~@Space~.Inner in 1~}^(~)~)~{~}",
            [.type("Space", .qualifier), .type("Inner", .signature)]
        )
    ]

    /// Extensions: heads, attributes in and on them, and what follows them.
    static let heads = headArguments + headClauses + bodies

    /// Generic arguments of the extended type, at any depth.
    private static let headArguments: [SiteSnippet] = [
        SiteSnippet(.headArgument, "extension Boxed<~Shop~>~{~}", [.type("Shop", .extensionHead)]),
        SiteSnippet(
            .headArgument,
            "extension Boxed<~Crate<~Shop~>~>~{~}",
            [.type("Crate", .extensionHead), .type("Shop", .extensionHead)]
        ),
        SiteSnippet(
            .headArgument,
            "extension Boxed<~Outer~.Inner~>~{~}",
            [.type("Outer", .qualifier), .type("Inner", .extensionHead)]
        ),
        SiteSnippet(
            .headArgument,
            "extension Outer~.Boxed<~Shop~>~{~}",
            [.type("Outer", .qualifier), .type("Shop", .extensionHead)]
        ),
        SiteSnippet(
            .attributeInside,
            "extension Boxed<~@Desk (~Shop~) -> Void~>~{~}",
            [.type("Desk", .attributeName), .type("Shop", .extensionHead)]
        )
    ]

    /// `where` clauses: an extension's, and a type's and a method's, which
    /// are no extension's.
    private static let headClauses: [SiteSnippet] = [
        SiteSnippet(.headWhere, "extension Crate where Element == Shop~{~}", [.type("Shop", .extensionHead)]),
        SiteSnippet(.headWhere, "extension Crate where Element~:~Shop~{~}", [.type("Shop", .extensionHead)]),
        SiteSnippet(
            .headWhere,
            "extension Crate where Element == Outer~.Boxed<~Shop~>~{~}",
            [.type("Outer", .qualifier), .type("Boxed", .extensionHead), .type("Shop", .extensionHead)]
        ),
        SiteSnippet(.headWhere, "struct Host<~Element~> where Element~:~Shop~{~}", [.type("Shop", .plain)]),
        SiteSnippet(
            .headWhere,
            "extension Crate~{~func open^(~) where Element~:~Shop~{~}~}",
            [.type("Shop", .plain)]
        ),
        SiteSnippet(
            .attributeInside,
            "extension Crate where Element == @Desk (~Shop~) -> Void~{~}",
            [.type("Desk", .attributeName), .type("Shop", .extensionHead)]
        )
    ]

    /// Members and inheritance clauses, which are no head.
    private static let bodies: [SiteSnippet] = [
        SiteSnippet(
            .extensionBody,
            "extension Crate~{~func open^(~row~:~Boxed<~Shop~>~)~{~}~}",
            [.type("Boxed", .plain), .type("Shop", .plain)]
        ),
        SiteSnippet(
            .extensionBody,
            "extension Crate~:~Boxed<~Shop~>~{~}",
            [.type("Boxed", .plain), .type("Shop", .plain)]
        ),
        SiteSnippet(
            .extensionBody,
            "extension Crate<~Tag~>~{~func open^(~row~:~Int = Shop~.shared~)~{~}~}",
            [.type("Tag", .extensionHead), .type("Shop", .signature), .member("shared")]
        ),
        SiteSnippet(.extensionBody, "@Desk extension Crate~{~}", [.type("Desk", .attributeName)])
    ]
}
