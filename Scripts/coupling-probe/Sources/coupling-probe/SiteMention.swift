//
//  SiteMention.swift
//  coupling-probe
//
//  One explicit type mention the checker asks about (M7b design §5.3): the
//  index occurrence's position and the name it gives the type.
//

/// A type mention to classify.
struct SiteMention: Codable {
    /// The occurrence's 1-based line.
    let line: Int
    /// The occurrence's 1-based column in UTF-8 bytes, as the index counts it.
    let column: Int
    /// The occurrence's name: the type's name, without backticks.
    let name: String
}
