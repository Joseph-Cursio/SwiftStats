//
//  CrossCheckPlanting.swift
//  SwiftStatsCoreTests
//
//  A consistent `CrossCheckWorld` and the causes planted in it, as
//  `CrossCheckWorldGen` draws them. `world.facts` is the cross-check's input
//  and `world.items` what it must give.
//

@testable import SwiftStatsCore

/// A world, before and after its causes are planted.
struct CrossCheckPlanting: Sendable {
    /// A cause and where it was planted.
    struct Plant: Sendable, CustomStringConvertible {
        /// The cause.
        let cause: CrossCheckCause
        /// Its site, in the world it was planted in.
        let site: CrossCheckSite

        /// The cause and its site.
        var description: String {
            "\(cause) at \(site)"
        }
    }

    /// The decisions behind `base`.
    let draft: CrossCheckWorldDraft
    /// Whether there are no causes, one, two apart or two on one item.
    let shape: CrossCheckCauseDraft.Shape
    /// The world with no cause planted.
    let base: CrossCheckWorld
    /// The causes, in the order they were planted.
    let plants: [Plant]
    /// The world with the causes planted.
    let world: CrossCheckWorld

    /// The causes and their sites, on one line.
    var causes: String {
        guard plants.isEmpty == false else {
            return "no cause"
        }
        return plants.map(\.description).joined(separator: shape == .together ? " sharing with " : " and ")
    }

    /// The world's targets, on one line.
    var targets: String {
        world.targets.map { $0.name + ($0.isTest ? " (test)" : "") + ($0.isPlugin ? " (plugin)" : "") }
            .joined(separator: ", ")
    }
}
