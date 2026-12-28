//
//  SiteSnippetGen+Contexts.swift
//  SwiftStatsCoreTests
//
//  The table of site contexts: pieces of Swift, each with the class of its
//  mentions. This file has the types, the expressions and the default
//  values. Attributes, extension heads, enum case patterns, module
//  selectors and mentions that aren't found are in the files beside it.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//  Each class was given when its piece was written, none from a run.
//
//  How to read a row: `~`, `^` and a space are `SiteJoint`s. A mark stands
//  at the first word that spells its place. `Outer`, `Middle`, `Inner`,
//  `Shop`, `Boxed`, `Desk`, `Tag` and the like are package types; `Int`,
//  `Void` and `Host`, the declaration a piece stands in, are never marked.
//

@testable import SwiftStatsCore

/// The table of contexts.
extension SiteSnippetGen {
    /// Every row, in the order of the contexts' list.
    static let contexts = types + expressions + defaults + attributes + heads + patterns + selectors + lost

    /// Types: annotations, bases of member types, and chains.
    static let types: [SiteSnippet] = [
        SiteSnippet(.annotation, "let row~:~Shop", [.type("Shop", .plain)]),
        SiteSnippet(.annotation, "let row~:~[~Shop~]", [.type("Shop", .plain)]),
        SiteSnippet(.annotation, "let row~:~Boxed<~Shop~>", [.type("Boxed", .plain), .type("Shop", .plain)]),
        SiteSnippet(
            .annotation,
            "func open^(~row~:~Shop~) -> Desk~{~}",
            [.type("Shop", .plain), .type("Desk", .plain)]
        ),
        SiteSnippet(.typeBase, "let row~:~Outer~.Inner", [.type("Outer", .qualifier), .type("Inner", .plain)]),
        // A base's generic argument is no base.
        SiteSnippet(
            .typeBase,
            "let row~:~Outer<~Shop~>~.Inner",
            [.type("Outer", .qualifier), .type("Shop", .plain), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .typeBase,
            "let row~:~Boxed<~Outer~.Inner~>",
            [.type("Boxed", .plain), .type("Outer", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .typeChain,
            "let row~:~Outer~.Middle~.Inner",
            [.type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .typeChain,
            "let row~:~Outer~.Middle<~Shop~>~.Inner",
            [
                .type("Outer", .qualifier), .type("Middle", .qualifier), .type("Shop", .plain),
                .type("Inner", .plain)
            ]
        ),
        SiteSnippet(
            .typeChain,
            "let row~:~Outer~.Middle~.Inner<~Shop~>",
            [
                .type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain),
                .type("Shop", .plain)
            ]
        )
    ]

    /// Expressions: bases, chains, explicit initialisers and typealiases.
    static let expressions = bases + chains + initialisers + aliases

    /// An expression's first part: before a package type, before one at which
    /// only the constructor is filed, and before anything else.
    private static let bases: [SiteSnippet] = [
        SiteSnippet(
            .expressionBase,
            "Outer~.Inner^(~)",
            [.type("Outer", .qualifier), .type("Inner", .plain), .constructor(at: "Inner")]
        ),
        SiteSnippet(
            .expressionBase,
            "let row = Outer~.Inner~.self",
            [.type("Outer", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .expressionBase,
            "let row = Outer<~Shop~>~.Inner^(~)",
            [
                .type("Outer", .qualifier), .type("Shop", .plain), .type("Inner", .plain),
                .constructor(at: "Inner")
            ]
        ),
        // The last part's generic arguments don't make it a base.
        SiteSnippet(
            .expressionBase,
            "let row = Outer~.Boxed<~Shop~>^(~)",
            [
                .type("Outer", .qualifier), .type("Boxed", .plain), .constructor(at: "Boxed"),
                .type("Shop", .plain)
            ]
        ),
        SiteSnippet(
            .constructorOnly,
            "let row = Outer~.Inner^(~)",
            [.type("Outer", .qualifier), .constructor(at: "Inner")]
        ),
        SiteSnippet(
            .constructorOnly,
            "let row = Outer~.Middle~.Inner^(~)",
            [.type("Outer", .qualifier), .type("Middle", .qualifier), .constructor(at: "Inner")]
        ),
        SiteSnippet(.staticBase, "Shop~.open^(~)", [.type("Shop", .plain), .member("open")]),
        SiteSnippet(.staticBase, "let row = Shop~.shared", [.type("Shop", .plain), .member("shared")]),
        SiteSnippet(
            .staticBase,
            "let row = Boxed<~Shop~>~.shared",
            [.type("Boxed", .plain), .type("Shop", .plain), .member("shared")]
        ),
        SiteSnippet(.staticBase, "let row = Shop~.self", [.type("Shop", .plain)]),
        // An enum case outside a pattern, where the type is filed once.
        SiteSnippet(.staticBase, "let row = Failure~.missing", [.type("Failure", .plain), .enumCase("missing")]),
        // A metatype is no member type.
        SiteSnippet(.staticBase, "let row~:~Shop~.Type", [.type("Shop", .plain)]),
        SiteSnippet(
            .staticBase,
            "let row~:~Outer~.Inner~.Type",
            [.type("Outer", .qualifier), .type("Inner", .plain)]
        )
    ]

    /// Chains of three and more, ended by a type and by a static member.
    private static let chains: [SiteSnippet] = [
        SiteSnippet(
            .expressionChain,
            "Outer~.Middle~.Inner^(~)",
            [
                .type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain),
                .constructor(at: "Inner")
            ]
        ),
        SiteSnippet(
            .expressionChain,
            "let row = Outer~.Middle~.Inner~.self",
            [.type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .expressionChain,
            "let row = Outer~.Middle<~Shop~>~.Inner^(~)",
            [
                .type("Outer", .qualifier), .type("Middle", .qualifier), .type("Shop", .plain),
                .type("Inner", .plain), .constructor(at: "Inner")
            ]
        ),
        SiteSnippet(
            .chainToStatic,
            "let row = Outer~.Middle~.shared",
            [.type("Outer", .qualifier), .type("Middle", .plain), .member("shared")]
        ),
        SiteSnippet(
            .chainToStatic,
            "let row = Outer~.Middle<~Shop~>~.open^(~)",
            [.type("Outer", .qualifier), .type("Middle", .plain), .type("Shop", .plain), .member("open")]
        ),
        SiteSnippet(
            .chainToStatic,
            "let row = Outer~.Middle~.Inner~.shared",
            [
                .type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain),
                .member("shared")
            ]
        )
    ]

    /// Explicit initialisers: `init` names no nested type, though the index
    /// files a constructor of a package type at it.
    private static let initialisers: [SiteSnippet] = [
        SiteSnippet(
            .explicitInit,
            "let row = Ledger~.init^(~count~:~1~)",
            [.type("Ledger", .plain), .constructor(at: "init")]
        ),
        SiteSnippet(
            .explicitInit,
            "let row = Outer~.Ledger~.init^(~count~:~1~)",
            [.type("Outer", .qualifier), .type("Ledger", .plain), .constructor(at: "init")]
        ),
        SiteSnippet(
            .explicitInit,
            "let row = Boxed<~Shop~>~.init^(~)",
            [.type("Boxed", .plain), .type("Shop", .plain), .constructor(at: "init")]
        ),
        SiteSnippet(
            .explicitInit,
            "func open^(~row~:~Int = Ledger~.init^(~count~:~1~)~)~{~}",
            [.type("Ledger", .signature), .constructor(at: "init")]
        ),
        SiteSnippet(
            .explicitInit,
            "func open^(~row~:~Int = Outer~.Ledger~.init^(~count~:~1~)~)~{~}",
            [.type("Outer", .qualifier), .type("Ledger", .signature), .constructor(at: "init")]
        )
    ]

    /// Typealiases at the member place, which count as package types do.
    private static let aliases: [SiteSnippet] = [
        SiteSnippet(
            .aliasBase,
            "let row = Depot~.Away~.make^(~)",
            [.type("Depot", .qualifier), .alias("Away"), .member("make")]
        ),
        SiteSnippet(.aliasBase, "let row = Depot~.Away~.self", [.type("Depot", .qualifier), .alias("Away")]),
        SiteSnippet(
            .aliasBase,
            "let row = Depot~.Middle~.Away~.make^(~)",
            [.type("Depot", .qualifier), .type("Middle", .qualifier), .alias("Away"), .member("make")]
        ),
        SiteSnippet(
            .aliasBase,
            "let row = Depot~.Away~.Inner^(~)",
            [.type("Depot", .qualifier), .alias("Away"), .type("Inner", .plain), .constructor(at: "Inner")]
        ),
        SiteSnippet(
            .aliasBase,
            "func open^(~row~:~Int = Depot~.Away~.make^(~)~)~{~}",
            [.type("Depot", .qualifier), .alias("Away"), .member("make")]
        )
    ]

    /// Default values of parameters. A parameter's type and a result type
    /// are none, and a base is a qualifier in a default value too.
    static let defaults: [SiteSnippet] = [
        SiteSnippet(
            .parameterDefault,
            "func open^(~row~:~Desk = Shop^(~)~) -> Tag~{~}",
            [
                .type("Desk", .plain), .type("Shop", .signature), .constructor(at: "Shop"),
                .type("Tag", .plain)
            ]
        ),
        SiteSnippet(
            .parameterDefault,
            "struct Host~{~init^(~row~:~Int = Shop~.shared~)~{~}~}",
            [.type("Shop", .signature), .member("shared")]
        ),
        SiteSnippet(
            .parameterDefault,
            "struct Host~{~subscript^(~row~:~Int = Shop~.shared~) -> Int~{~0~}~}",
            [.type("Shop", .signature), .member("shared")]
        ),
        SiteSnippet(
            .parameterDefault,
            "func open^(~row~:~Int = Outer~.Inner^(~)~)~{~}",
            [.type("Outer", .qualifier), .type("Inner", .signature), .constructor(at: "Inner")]
        ),
        SiteSnippet(
            .parameterDefault,
            "func open^(~row~:~Int = Outer~.Middle~.shared~)~{~}",
            [.type("Outer", .qualifier), .type("Middle", .signature), .member("shared")]
        ),
        // Types written in a default value stand in it as well.
        SiteSnippet(
            .parameterDefault,
            "func open^(~row~:~Int = Boxed<~Outer~.Inner~>^(~)~)~{~}",
            [
                .type("Boxed", .signature), .constructor(at: "Boxed"), .type("Outer", .qualifier),
                .type("Inner", .signature)
            ]
        ),
        SiteSnippet(
            .caseDefault,
            "enum Host~{~case open^(~row~:~Desk = Shop~.shared~)~}",
            [.type("Desk", .plain), .type("Shop", .signature), .member("shared")]
        ),
        SiteSnippet(
            .caseDefault,
            "enum Host~{~case open^(~Int = Outer~.Inner^(~)~)~}",
            [.type("Outer", .qualifier), .type("Inner", .signature), .constructor(at: "Inner")]
        )
    ]
}
