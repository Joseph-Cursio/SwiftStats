//
//  CrossCheckSide.swift
//  SwiftStatsCore
//
//  Which side holds a one-sided cross-check item (M7b, design §6.6): the
//  index, or the syntax side. A module value item belongs to neither, and
//  its side is null; items are ordered `index`, `syntax`, then null.
//

/// The side a cross-check item is on.
public enum CrossCheckSide: String, Codable, Sendable {
    /// M7's index results.
    case index
    /// SwiftCodeMetrics' values.
    case syntax

    /// The sides in item order, none last.
    private static let listed: [Self?] = [.index, .syntax, nil]

    /// The place of `side` in item order: `index`, `syntax`, then none.
    static func rank(_ side: Self?) -> Int {
        listed.firstIndex(of: side) ?? listed.count
    }
}
