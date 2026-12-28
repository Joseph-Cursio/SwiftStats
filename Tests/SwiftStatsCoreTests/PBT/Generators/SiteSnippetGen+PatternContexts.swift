//
//  SiteSnippetGen+PatternContexts.swift
//  SwiftStatsCoreTests
//
//  The table of site contexts: enum case patterns, module selectors and
//  mentions that aren't found. `SiteSnippetGen+Contexts.swift` says how to
//  read a row.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//
//  Left open by the words: where a member written with a module selector
//  has its occurrence (`Outer.Core::Inner`). Read here as at `Core`, where
//  step 1 says the index files the mention of what follows the `::`, so
//  step 2 must look at `Core` to find that `Outer` qualifies `Inner`.
//
//  `selectedPatterns` came later, from an author who had read the product:
//  a scan's index store files the type at `Core` in `Failure.Core::missing`
//  and the case at `missing`. The classes are those the words give the same
//  patterns without a selector.
//

@testable import SwiftStatsCore

/// The contexts of patterns, module selectors and mentions not found.
extension SiteSnippetGen {
    /// Enum case patterns. The index files the type again at the case name,
    /// whose place names a case, so the base is no qualifier.
    static let patterns = casePatterns + genericPatterns + aliasPatterns + selectedPatterns

    /// Patterns whose base spells the type.
    private static let casePatterns: [SiteSnippet] = [
        SiteSnippet(
            .casePattern,
            "do~{~try open^(~)~} catch Failure~.missing~{~}",
            [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .casePattern,
            "do~{~try open^(~)~} catch Failure~.missing^(~let code~)~{~}",
            [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .casePattern,
            "if case Failure~.missing = row~{~}",
            [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .casePattern,
            "switch row~{~case Failure~.missing~:~break\ndefault~:~break~}",
            [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .casePattern,
            "do~{~try open^(~)~} catch Outer~.Failure~.missing~{~}",
            [
                .type("Outer", .qualifier), .type("Failure", .plain), .type("Failure", at: "missing", .plain),
                .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .casePattern,
            "func open^(~row~:~Int = {~if case Outer~.Failure~.missing = code~{~}~}^(~)~)~{~}",
            [
                .type("Outer", .qualifier), .type("Failure", .signature),
                .type("Failure", at: "missing", .signature), .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .casePattern,
            "@Tagged(~{~if case Failure~.missing = code~{~}~}~) var row~:~Int",
            [
                .type("Tagged", .attributeName), .type("Failure", .signature),
                .type("Failure", at: "missing", .signature), .enumCase("missing")
            ]
        )
    ]

    /// Patterns whose base has generic arguments, which are read through.
    private static let genericPatterns: [SiteSnippet] = [
        SiteSnippet(
            .genericCasePattern,
            "do~{~try open^(~)~} catch Boxed<~Shop~>~.missing~{~}",
            [
                .type("Boxed", .plain), .type("Shop", .plain), .type("Boxed", at: "missing", .plain),
                .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .genericCasePattern,
            "do~{~try open^(~)~} catch Outer~.Boxed<~Shop~>~.missing~{~}",
            [
                .type("Outer", .qualifier), .type("Boxed", .plain), .type("Shop", .plain),
                .type("Boxed", at: "missing", .plain), .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .genericCasePattern,
            "func open^(~row~:~Int = {~if case Boxed<~Shop~>~.missing = code~{~}~}^(~)~)~{~}",
            [
                .type("Boxed", .signature), .type("Shop", .signature),
                .type("Boxed", at: "missing", .signature), .enumCase("missing")
            ]
        )
    ]

    /// Patterns whose base is a typealias of `Failure`: the type is filed at
    /// the case name alone, and its token is the alias.
    private static let aliasPatterns: [SiteSnippet] = [
        SiteSnippet(
            .aliasCasePattern,
            "do~{~try open^(~)~} catch Plainly~.missing~{~}",
            [.alias("Plainly"), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .aliasCasePattern,
            "do~{~try open^(~)~} catch Outer~.Away~.missing~{~}",
            [
                .type("Outer", .qualifier), .alias("Away"), .type("Failure", at: "missing", .plain),
                .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .aliasCasePattern,
            "func open^(~row~:~Int = {~if case Plainly~.missing = code~{~}~}^(~)~)~{~}",
            [.alias("Plainly"), .type("Failure", at: "missing", .signature), .enumCase("missing")]
        ),
        SiteSnippet(
            .aliasCasePattern,
            "func open^(~row~:~Int = {~if case Outer~.Away~.missing = code~{~}~}^(~)~)~{~}",
            [
                .type("Outer", .qualifier), .alias("Away"), .type("Failure", at: "missing", .signature),
                .enumCase("missing")
            ]
        )
    ]

    /// Patterns whose case name follows a module selector: the type is filed
    /// again at the module, the case at its name.
    private static let selectedPatterns: [SiteSnippet] = [
        SiteSnippet(
            .selectedCasePattern,
            "do~{~try open^(~)~} catch Failure~.Core^::^missing~{~}",
            [.type("Failure", .plain), .type("Failure", at: "Core", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .selectedCasePattern,
            "do~{~try open^(~)~} catch Boxed<~Shop~>~.Core^::^missing~{~}",
            [
                .type("Boxed", .plain), .type("Shop", .plain), .type("Boxed", at: "Core", .plain),
                .enumCase("missing")
            ]
        ),
        SiteSnippet(
            .selectedCasePattern,
            "do~{~try open^(~)~} catch Plainly~.Core^::^missing~{~}",
            [.alias("Plainly"), .type("Failure", at: "Core", .plain), .enumCase("missing")]
        ),
        SiteSnippet(
            .selectedCasePattern,
            "func open^(~row~:~Int = {~if case Outer~.Failure~.Core^::^missing = code~{~}~}^(~)~)~{~}",
            [
                .type("Outer", .qualifier), .type("Failure", .signature),
                .type("Failure", at: "Core", .signature), .enumCase("missing")
            ]
        )
    ]

    /// Module selectors: a mention at the module is of the name after `::`.
    static let selectors: [SiteSnippet] = [
        SiteSnippet(.moduleSelector, "let row~:~Core^::^Shop", [.type("Shop", at: "Core", .plain)]),
        SiteSnippet(
            .moduleSelector,
            "let row~:~Core^::^Outer~.Inner",
            [.type("Outer", at: "Core", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .moduleSelector,
            "let row~:~Outer~.Core^::^Inner",
            [.type("Outer", .qualifier), .type("Inner", at: "Core", .plain)]
        ),
        SiteSnippet(
            .moduleSelector,
            "func open^(~row~:~Int = Core^::^Shop~.shared~)~{~}",
            [.type("Shop", at: "Core", .signature), .member("shared")]
        ),
        SiteSnippet(
            .moduleSelector,
            "@Core^::^Desk var row~:~Int",
            [.type("Desk", at: "Core", .attributeName)]
        ),
        SiteSnippet(
            .moduleSelector,
            "@Tagged(~Core^::^Shop~.self~) var row~:~Int",
            [.type("Tagged", .attributeName), .type("Shop", at: "Core", .signature)]
        ),
        SiteSnippet(
            .moduleSelector,
            "extension Boxed<~Core^::^Shop~>~{~}",
            [.type("Shop", at: "Core", .extensionHead)]
        ),
        SiteSnippet(
            .moduleSelector,
            "let row = Core^::^Outer~.Inner~.self",
            [.type("Outer", at: "Core", .qualifier), .type("Inner", .plain)]
        ),
        SiteSnippet(
            .moduleSelector,
            "let row = Outer~.Core^::^Inner~.self",
            [.type("Outer", .qualifier), .type("Inner", at: "Core", .plain)]
        )
    ]

    /// Mentions that aren't found.
    static let lost: [SiteSnippet] = [
        // Another name at the position.
        SiteSnippet(.notFound, "let row~:~Shop", [.lost("Desk", at: "Shop")]),
        SiteSnippet(.notFound, "let row~:~Core^::^Shop", [.lost("Desk", at: "Core")]),
        // A case's name outside a pattern has no base to go to.
        SiteSnippet(
            .notFound,
            "let row = Failure~.missing",
            [.type("Failure", .plain), .lost("Failure", at: "missing"), .enumCase("missing")]
        ),
        // In a comment that belongs to the `:`. The mark is at the comment's
        // word, the first of the two.
        SiteSnippet(.notFound, "let row~:^/*Shop*/~Shop", [.lost("Shop", at: "Shop")]),
        // In a file that wasn't parsed.
        SiteSnippet(.notFound, "let row~:~Shop", [.lost("Shop", at: "Shop")], isParsed: false)
    ]
}
