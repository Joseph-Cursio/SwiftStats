//
//  CrossCheckCycleCase.swift
//  SwiftStatsCoreTests
//
//  The input of the property about family group (c) of
//  `CrossCheckCauses`: cycles.
//  Its description shows that part of the world.
//

@testable import SwiftStatsCore
import Testing

/// A world with causes of family group (c).
struct CrossCheckCycleCase: CustomTestStringConvertible, Sendable {
    /// The world and its causes.
    let planting: CrossCheckPlanting

    /// The causes, the targets, and both sides' edges.
    var testDescription: String {
        let world = planting.world
        let labels = world.labelsByUSR
        let syntax = world.syntaxEdges.map { edge in
            "\(world.label(of: edge.source)) > \(world.label(of: edge.target))"
        }
        let index = world.indexLinks.filter { $0.mask.contains(.edge) }.map { link in
            [link.source, link.target].map { $0.flatMap { labels[$0] } ?? "?" }.joined(separator: " > ")
        }
        return "\(planting.causes); targets \(planting.targets); syntax edges \(syntax.joined(separator: ", ")); "
            + "index edges \(index.joined(separator: ", "))"
    }
}
