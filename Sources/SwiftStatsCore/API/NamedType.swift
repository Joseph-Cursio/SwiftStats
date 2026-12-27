//
//  NamedType.swift
//  SwiftStatsCore
//
//  A name a file declares for a type outside every body, which an
//  extension can name its type by, or use alone in its `where` clause when
//  the type it extends has it (PRD §7.5).
//

/// A type, typealias or associated type.
struct NamedType {
    /// Its name as written.
    let name: String
    /// The path of the type it is in, as its file writes it; nil at file
    /// scope.
    let parent: String?
    /// How many types are open around it inside an extension; nil when it is
    /// in none.
    let depthInExtension: Int?
    /// Its file.
    let file: String
    /// Whether other files see it: it isn't written `private` or
    /// `fileprivate`, nor is the extension it takes its level from.
    let isShared: Bool
    /// The `#if`s it is compiled under.
    let conditions: BuildConditions
    /// For a typealias, the path of its type as written.
    let value: String?
}
