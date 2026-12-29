//
//  SiteExpectation.swift
//  SwiftStatsCoreTests
//
//  What the words of §5.3 give for one occurrence of a `SiteSnippet`.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

@testable import SwiftStatsCore

/// What an occurrence's site must be.
enum SiteExpectation: Sendable, Equatable {
    /// The occurrence is no type mention: it is only there to be looked up.
    case notAsked
    /// Step 1 finds no token: the site is nil, and it counts as not found.
    case notFound
    /// The class the mention must have.
    case site(ReferenceSite)
}
