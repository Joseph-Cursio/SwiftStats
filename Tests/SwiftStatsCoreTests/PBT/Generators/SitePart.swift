//
//  SitePart.swift
//  SwiftStatsCoreTests
//
//  A part of a `SiteSnippet`'s text.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

/// Fixed text, or a place between two tokens.
enum SitePart: Sendable, Equatable {
    /// A place that spaces, line breaks and comments may go.
    case joint(SiteJoint)
    /// Text that stays as it is.
    case text(String)
}
