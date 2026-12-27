//
//  CrossCheckModuleCase.swift
//  SwiftStatsCoreTests
//
//  The input of the property about family group (a) of
//  `CrossCheckCauses`: module pairs, module values and test targets.
//  Its description shows that part of the world.
//

@testable import SwiftStatsCore
import Testing

/// A world with causes of family group (a).
struct CrossCheckModuleCase: CustomTestStringConvertible, Sendable {
    /// The world and its causes.
    let planting: CrossCheckPlanting

    /// The causes, the targets and both sides' imports.
    var testDescription: String {
        let world = planting.world
        let syntax = world.imports.map { "\($0.fromModule) > \($0.toModule)" }.joined(separator: ", ")
        let index = world.moduleEdges.map { "\($0.fromModule) > \($0.toModule)" }.joined(separator: ", ")
        return "\(planting.causes); targets \(planting.targets); syntax imports \(syntax); index edges \(index)"
    }
}
