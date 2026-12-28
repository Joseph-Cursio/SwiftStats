//
//  SiteMark.swift
//  SwiftStatsCoreTests
//
//  One occurrence of a `SiteSnippet`: where it is filed, what it names, and
//  the class it must have.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

@testable import SwiftStatsCore

/// An occurrence in a snippet.
struct SiteMark: Sendable, Equatable {
    /// The word it is filed at: the first in the snippet that is spelled so.
    let place: String
    /// The name of the symbol it is of. It differs from `place` for a module
    /// selector's module, for a type filed again at a case's name, and for a
    /// mention that isn't found.
    let name: String
    /// The kind of symbol it is of.
    let filing: SiteFiling
    /// What its site must be.
    let expected: SiteExpectation

    /// A mention of the type `name` where it is spelled.
    static func type(_ name: String, _ site: ReferenceSite) -> Self {
        type(name, at: name, site)
    }

    /// A mention of the type `name`, filed at the word `place`.
    static func type(_ name: String, at place: String, _ site: ReferenceSite) -> Self {
        Self(place: place, name: name, filing: .type, expected: .site(site))
    }

    /// A mention of the type `name`, filed at the word `place`, that isn't
    /// found.
    static func lost(_ name: String, at place: String) -> Self {
        Self(place: place, name: name, filing: .type, expected: .notFound)
    }

    /// The typealias `name`, which is no type mention.
    static func alias(_ name: String) -> Self {
        Self(place: name, name: name, filing: .typeAlias, expected: .notAsked)
    }

    /// The enum case `name`.
    static func enumCase(_ name: String) -> Self {
        Self(place: name, name: name, filing: .enumCase, expected: .notAsked)
    }

    /// A constructor filed at the word `place`, a type's name or `init`.
    static func constructor(at place: String) -> Self {
        Self(place: place, name: "init", filing: .constructor, expected: .notAsked)
    }

    /// The static property or function `name`.
    static func member(_ name: String) -> Self {
        Self(place: name, name: name, filing: .staticMember, expected: .notAsked)
    }
}
