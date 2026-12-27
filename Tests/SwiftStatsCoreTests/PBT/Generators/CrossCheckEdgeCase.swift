//
//  CrossCheckEdgeCase.swift
//  SwiftStatsCoreTests
//
//  The input of the property about family group (b) of
//  `CrossCheckCauses`: type edges and referrers.
//  Its description shows that part of the world.
//

@testable import SwiftStatsCore
import Testing

/// A world with causes of family group (b).
struct CrossCheckEdgeCase: CustomTestStringConvertible, Sendable {
    /// The world and its causes.
    let planting: CrossCheckPlanting

    /// The causes, the targets, and the types with an edge or none.
    var testDescription: String {
        let world = planting.world
        let edges = world.syntaxEdges.map { edge in
            "\(world.label(of: edge.source)) > \(world.label(of: edge.target))"
        }
        let types = world.syntaxTypes.map { world.label(of: $0.identity) }
        return "\(planting.causes); targets \(planting.targets); types \(types.joined(separator: ", ")); "
            + "syntax edges \(edges.joined(separator: ", "))"
    }
}
