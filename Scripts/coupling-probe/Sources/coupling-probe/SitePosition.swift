//
//  SitePosition.swift
//  coupling-probe
//
//  A place in a file as the index gives it (M7b design §5.3): a 1-based
//  line and a 1-based column in UTF-8 bytes, where line 1 of a file with a
//  byte order mark counts the mark's 3 bytes.
//

/// A line and column, as the index counts them.
struct SitePosition: Codable, Hashable {
    /// The 1-based line.
    let line: Int
    /// The 1-based column in UTF-8 bytes.
    let column: Int
}
