//
//  SiteFiling.swift
//  SwiftStatsCoreTests
//
//  What the index files at a place of a `SiteSnippet`.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

/// The kind of symbol an occurrence of a snippet names.
enum SiteFiling: Sendable, Hashable {
    /// A constructor of a package type.
    case constructor
    /// An enum case.
    case enumCase
    /// A static property or function.
    case staticMember
    /// A package type itself: a type mention.
    case type
    /// A typealias, whatever it stands for.
    case typeAlias
}
