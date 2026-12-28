//
//  ReferenceSitePBT+Examples.swift
//  SwiftStatsCoreTests
//
//  The site class property's named examples (M7b, design §5.3), each a
//  small file through the property's check: a chain's middle part (erratum
//  E6), the base of a static member, and an enum case pattern's base, at
//  the base and at the case name (errata E7 and E18).
//

@testable import SwiftStatsCore
import Testing

extension ReferenceSitePBT {
    /// A file of `snippets` with nothing drawn: the least between their
    /// tokens, and no byte order mark.
    static func world(_ snippets: [SiteSnippet]) -> SiteWorld {
        SiteWorld(lead: nil, pieces: snippets.map { SitePiece($0) }, hasByteOrderMark: false, lineBreak: "\n")
    }

    /// The classes the product gives `world`'s mentions, in order.
    static func sites(of world: SiteWorld) -> [ReferenceSite?] {
        var classifier = ReferenceSite.Classifier(
            parsed: world.parsed,
            occurrences: world.occurrences,
            namesPackageType: SiteWorld.namesPackageType
        )
        return world.asked.map { mention in
            classifier.site(of: OccurrenceFacts.Located(file: mention.file, occurrence: mention.occurrence))
        }
    }

    @Test("a chain's middle part is a qualifier before a type, in a type and in an expression, and its last isn't")
    func chainMiddleQualifies() {
        let world = Self.world([
            SiteSnippet(
                .typeChain,
                "let row: Outer.Middle.Inner",
                [.type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain)]
            ),
            SiteSnippet(
                .expressionChain,
                "let row = Outer.Middle.Inner.self",
                [.type("Outer", .qualifier), .type("Middle", .qualifier), .type("Inner", .plain)]
            )
        ])

        #expect(Self.check(Self.sites(of: world), of: world))
    }

    @Test("the base of a static member is plain, and a default value's signature, though a type is named beside it")
    func staticMemberIsPlain() {
        let world = Self.world([
            SiteSnippet(.staticBase, "let row = Shop.shared", [.type("Shop", .plain), .member("shared")]),
            SiteSnippet(
                .parameterDefault,
                "func open(row: Desk = Shop.shared) {}",
                [.type("Desk", .plain), .type("Shop", .signature), .member("shared")]
            )
        ])

        #expect(Self.check(Self.sites(of: world), of: world))
    }

    @Test("a pattern's base is plain at the base and at the case name, also with generic arguments or as an alias")
    func patternBaseFound() {
        let world = Self.world([
            SiteSnippet(
                .casePattern,
                "do {} catch Failure.missing {}",
                [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
            ),
            SiteSnippet(
                .genericCasePattern,
                "do {} catch Boxed<Int>.missing {}",
                [.type("Boxed", .plain), .type("Boxed", at: "missing", .plain), .enumCase("missing")]
            ),
            SiteSnippet(
                .aliasCasePattern,
                "do {} catch Plainly.missing {}",
                [.alias("Plainly"), .type("Failure", at: "missing", .plain), .enumCase("missing")]
            )
        ])

        #expect(Self.check(Self.sites(of: world), of: world))
    }
}
