//
//  SiteJoint.swift
//  SwiftStatsCoreTests
//
//  The places in a `SiteSnippet` that spaces, line breaks and comments may
//  go, by Swift's grammar. A snippet's text spells each with one character.
//  Where it has none, nothing may go: after a `.`, after an attribute's `@`,
//  between an attribute's name and its `(`, and before a `<`.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

/// A place between two tokens.
enum SiteJoint: Character, Sendable, CaseIterable {
    /// Anything, or nothing.
    case free = "~"
    /// Spaces and block comments without a line break, or nothing: before a
    /// call's `(`, and on both sides of a module selector's `::`.
    case sameLine = "^"
    /// Anything that begins and ends with a space or a line break: two words
    /// or operators would join, or an operator's sides would differ.
    case spaced = " "

    /// The least that may stand here.
    var least: String {
        self == .spaced ? " " : ""
    }
}
