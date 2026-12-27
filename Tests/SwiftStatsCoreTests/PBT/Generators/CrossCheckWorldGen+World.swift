//
//  CrossCheckWorldGen+World.swift
//  SwiftStatsCoreTests
//
//  Builds the consistent world a `CrossCheckWorldDraft` describes: every
//  pair, value, edge, referrer and cycle is on both sides, or is one that
//  isn't compared, so it gives no item.
//
//  The base target holds, in this order:
//  - `Alpha` to `Beta` to `Gamma`, maybe on to `Delta` and maybe by way of
//    `Hub.Rim`, and `East` to `West` to `North`: two paths, so that two
//    causes can each close one;
//  - maybe the cycle of `Day` and `Night`, on its own or at the first path's
//    end;
//  - types with no edge: four to six at the top level, `Outer` and three
//    or four nested in it, and what `+Locals` adds.
//
//  Each other target has two types with no edge and two with one between
//  them, and maybe types of the base's names. The plugin and test targets
//  have types and no edges, since any edge or import of theirs is an item.
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// Facts that must give no item.
    enum Quiet: Int, CaseIterable, Sendable {
        /// A target imports itself, which isn't compared.
        case ownImport
        /// A target imports `Swift`, which isn't compared.
        case implicitImport
        /// A target imports one with no Swift source, which `cePackage`
        /// leaves out on both sides (erratum E13).
        case shimImport
        /// A function of another target names a type, which is no
        /// `caWithinModule` referrer.
        case farFunction
    }

    /// The test target.
    static let testTarget = "CoreTests"
    /// The plugin target.
    static let pluginTarget = "Gen"
    /// The modules of other packages. More than a draft's most imports of
    /// them, so that each target has one it doesn't import.
    static let outsideModules = ["Logging", "Numerics", "Argon", "Atomics"]
    /// The names of the base's two types that name each other.
    static let loopNames = ["Day", "Night"]
    /// The names of the first path's types.
    static let pathNames = ["Alpha", "Beta", "Gamma", "Delta"]
    /// The names of the base's types with no edge.
    static let idleNames = ["Desk", "Lamp", "Shelf", "Chair", "Stool", "Bench"]
    /// The nested type a path can go through, and the type around it.
    static let pathNested = (outer: "Hub", inner: "Hub.Rim")

    /// The orders two production targets can depend in, base first.
    private static let twoOrders = [["Core", "Ext"], ["Ext", "Core"]]
    /// The orders three can.
    private static let threeOrders = [
        ["Core", "Ext", "App"], ["Core", "App", "Ext"], ["Ext", "Core", "App"],
        ["App", "Core", "Ext"], ["Ext", "App", "Core"], ["App", "Ext", "Core"]
    ]
    /// The names production targets are listed by.
    static let listedNames = ["Core", "Ext", "App"]
    /// The second path.
    private static let otherPath = ["East", "West", "North"]
    /// The types nested in `Outer`.
    private static let nestedNames = ["Outer.Left", "Outer.Right", "Outer.Top", "Outer.Base"]
    /// Each other layer's types: two with no edge, then two with one.
    private static let layerNames = [["Cup", "Dish", "Fork", "Bowl"], ["Crate", "Barrel", "Chest", "Trunk"]]
    /// How many of a layer's types have no edge.
    private static let layerIdleCount = 2

    /// The layers of `draft`, the base first.
    static func layers(_ draft: CrossCheckWorldDraft) -> [String] {
        let orders = draft.package.shape == .pair ? twoOrders : threeOrders
        return orders[draft.package.order % orders.count]
    }

    /// Whether `draft` has the fact `quiet`.
    static func holds(_ quiet: Quiet, _ draft: CrossCheckWorldDraft) -> Bool {
        draft.package.quiet & (1 << quiet.rawValue) != 0
    }

    /// The labels of the base's types with no edge at the top level.
    static func idleLabels(_ draft: CrossCheckWorldDraft) -> [String] {
        let base = layers(draft)[0]
        return (0..<draft.base.idleCount).map { place in
            "\(base)/\(idleNames[(draft.base.firstIdle + place) % idleNames.count])"
        }
    }

    /// The labels of the first path's types, in its order.
    static func pathLabels(_ draft: CrossCheckWorldDraft) -> [String] {
        var names = Array(pathNames.prefix(draft.base.pathLength))
        if draft.base.isPathNested {
            names[1] = pathNested.inner
        }
        return names.map { "\(layers(draft)[0])/\($0)" }
    }

    /// The label of the first type with an edge in the first layer that imports
    /// the base.
    static func importerBusyLabel(_ draft: CrossCheckWorldDraft) -> String {
        let layer = layerImports(draft.package.shape)[0].importer
        return "\(layers(draft)[layer])/\(layerNames[layer - 1][layerIdleCount])"
    }

    /// The world `draft` describes.
    static func world(_ draft: CrossCheckWorldDraft) -> CrossCheckWorld {
        let layers = layers(draft)
        var world = CrossCheckWorld()
        world.namings = draft.crowd.namings
        for name in listedNames where layers.contains(name) {
            world.addTarget(name)
        }
        world.addTestTarget(testTarget)
        world.addPluginTarget(pluginTarget)
        addImports(to: &world, layers, draft.package)
        addPaths(to: &world, draft)
        for label in idleLabels(draft) {
            world.declare(label)
        }
        world.declare("\(layers[0])/Outer")
        for name in nestedNames.prefix(draft.base.nestedCount) {
            world.declare("\(layers[0])/\(name)")
        }
        for (place, layer) in layers.dropFirst().enumerated() {
            addLayer(to: &world, layer, names: layerNames[place], draft)
        }
        for name in ["Tool", "Kit", "Gear"] {
            world.declare("\(pluginTarget)/\(name)")
        }
        world.declare("\(testTarget)/DeskTests")
        addCrowd(to: &world, draft)
        addQuiet(to: &world, draft)
        return world
    }

    /// The places in the layers of each import `shape` has.
    static func layerImports(_ shape: CrossCheckWorldDraft.Shape) -> [(importer: Int, imported: Int)] {
        let (base, middle, top) = (0, 1, 2)
        switch shape {
        case .pair:
            return [(middle, base)]

        case .fork:
            return [(middle, base), (top, base)]

        case .chain:
            return [(middle, base), (top, base), (top, middle)]

        case .twoBases:
            return [(top, base), (top, middle)]
        }
    }

    /// Adds the imports between the targets and those of other packages.
    private static func addImports(
        to world: inout CrossCheckWorld,
        _ layers: [String],
        _ package: CrossCheckWorldDraft.Package
    ) {
        for (importer, imported) in layerImports(package.shape) {
            world.agreeImport(layers[importer], layers[imported])
        }
        let choices = (1 << layers.count) - 1
        let tested = 1 + package.tested % choices
        for (place, layer) in layers.enumerated() where tested & (1 << place) != 0 {
            world.agreeImport(testTarget, layer)
        }
        let importers = layers + [testTarget]
        for number in package.outside {
            let importer = importers[number % importers.count]
            let module = outsideModules[number / importers.count % outsideModules.count]
            if world.hasPair(importer, module) == false {
                world.agreeImport(importer, module)
            }
        }
    }

    /// Adds the base's paths and its cycle.
    private static func addPaths(to world: inout CrossCheckWorld, _ draft: CrossCheckWorldDraft) {
        let base = layers(draft)[0]
        var path = pathLabels(draft)
        if draft.base.isPathNested {
            world.declare("\(base)/\(pathNested.outer)")
        }
        let loop = loopNames.map { "\(base)/\($0)" }
        let other = otherPath.map { "\(base)/\($0)" }
        for label in path + other + (draft.base.loop == .absent ? [] : loop) {
            world.declare(label)
        }
        if draft.base.loop != .absent {
            world.agree(loop[0], loop[1])
            world.agree(loop[1], loop[0])
        }
        if draft.base.loop == .joined {
            path.append(loop[0])
        }
        for (source, target) in Array(zip(path, path.dropFirst())) + Array(zip(other, other.dropFirst())) {
            world.agree(source, target)
        }
    }

    /// Adds the types `names` of the target `layer`, and the twins of the
    /// base's: one that has an edge, then one that has none.
    private static func addLayer(
        to world: inout CrossCheckWorld,
        _ layer: String,
        names: [String],
        _ draft: CrossCheckWorldDraft
    ) {
        let labels = names.map { "\(layer)/\($0)" }
        for label in labels {
            world.declare(label)
        }
        let busy = labels.dropFirst(layerIdleCount)
        for (source, target) in zip(busy, busy.dropFirst()) {
            world.agree(source, target)
        }
        let twins = [pathLabels(draft)[0], idleLabels(draft)[0]].prefix(draft.crowd.twins).map { label in
            "\(layer)/\(CrossCheckWorld.path(of: label))"
        }
        for twin in twins {
            world.declare(twin)
        }
        if let twin = twins.first, let first = busy.first {
            world.agree(twin, first)
        }
    }

    /// Adds the facts that must give no item.
    private static func addQuiet(to world: inout CrossCheckWorld, _ draft: CrossCheckWorldDraft) {
        let layers = layers(draft)
        if holds(.ownImport, draft) {
            world.addImport(layers[1], layers[1])
        }
        if holds(.implicitImport, draft) {
            world.addImport(layers[0], "Swift")
        }
        if holds(.shimImport, draft) {
            world.agreeImport(layers[0], CrossCheckWorld.targetWithoutSwift)
        }
        if holds(.farFunction, draft) {
            let module = CrossCheckWorld.module(of: importerBusyLabel(draft))
            let key = world.addFunction(named: "launch", of: nil, in: module)
            world.refer(container: "record:\(key)", in: module, to: pathLabels(draft)[0])
        }
    }
}
