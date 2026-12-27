//
//  CrossCheckWorld+Sample.swift
//  SwiftStatsCoreTests
//
//  One small `CrossCheckWorld` with no cause planted, for hand-worked
//  examples. It has a place of every kind `CrossCheckSite` names, and
//  quiet facts that must give no item:
//  - an import of a target with no Swift source, which `cePackage` leaves
//    out on both sides (erratum E13);
//  - a self import and one of `Swift`, which aren't compared;
//  - a function of another target that names a type, which is no
//    `caWithinModule` referrer;
//  - types of one path in three targets, one of them with an edge.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// The sample's production targets.
    private static let sampleTargets = ["Core", "Ext", "App"]
    /// Its types.
    private static let sampleTypes = [
        "Core/Alpha", "Core/Beta", "Core/Gamma", "Core/Day", "Core/Night", "Core/Desk", "Core/Lamp",
        "Core/Outer", "Core/Outer.Left", "Core/Outer.Right", "Ext/Desk", "Ext/Cup", "App/Desk", "App/Crate",
        "Gen/Tool", "Gen/Kit"
    ]
    /// Its edges, held by both sides: a path of three types, a cycle of
    /// two, and an edge of a type whose path two other targets have.
    private static let sampleEdges = [
        ["Core/Alpha", "Core/Beta"], ["Core/Beta", "Core/Gamma"], ["Core/Day", "Core/Night"],
        ["Core/Night", "Core/Day"], ["App/Desk", "App/Crate"]
    ]
    /// Its imports, held by both sides.
    private static let sampleImports = [
        ["App", "Core"], ["App", "Ext"], ["App", "Logging"], ["Ext", "Core"], ["CoreTests", "Core"],
        ["Core", targetWithoutSwift]
    ]

    /// The sample.
    static var sample: Self {
        var world = Self()
        for target in sampleTargets {
            world.addTarget(target)
        }
        world.addTestTarget("CoreTests")
        world.addPluginTarget("Gen")
        for label in sampleTypes {
            world.declare(label)
        }
        for edge in sampleEdges {
            world.agree(edge[0], edge[1])
        }
        for pair in sampleImports {
            world.agreeImport(pair[0], pair[1])
        }
        world.addImport("Core", "Core")
        world.addImport("App", "Swift")
        world.refer(container: "record:App::func main()", in: "App", to: "Core/Alpha")
        return world
    }
}
