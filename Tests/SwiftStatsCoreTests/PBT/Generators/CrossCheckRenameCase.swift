//
//  CrossCheckRenameCase.swift
//  SwiftStatsCoreTests
//
//  The input of the property that renames a planted world: the world's
//  facts, and new names for some of its modules and types.
//

@testable import SwiftStatsCore
import Testing

/// A planted world and a rename.
struct CrossCheckRenameCase: CustomTestStringConvertible, Sendable {
    /// Which names are new ones.
    enum Reach: CaseIterable, Hashable, Sendable {
        /// All of them.
        case every
        /// Those whose number is odd: about half.
        case half
        /// The modules'.
        case modules
        /// Those in the path of a nested type.
        case nested
    }

    /// The family group of its causes.
    let group: CrossCheckCause.Group
    /// The world and its causes.
    let planting: CrossCheckPlanting
    /// Which names are new ones.
    let reach: Reach
    /// The rename.
    let map: CrossCheckRenameMap

    /// The causes and the new names.
    var testDescription: String {
        let names = map.names.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)" }
        return "\(planting.causes); targets \(planting.targets); \(names.joined(separator: ", "))"
    }
}
