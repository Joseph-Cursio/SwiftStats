//
//  CrossCheckWorldGen+Sites.swift
//  SwiftStatsCoreTests
//
//  The sites that could be one of a `CrossCheckSite.Place` in a world: a
//  short list that holds them all, in the world's own order.
//  `CrossCheckSite.holds(_:in:)` and `+Bounds` decide which of them are.
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// Sites with one end, by their two names.
    struct Places {
        /// The names of each.
        let names: [[String]]
        /// The end that a cause about one type changes.
        let end: CrossCheckSite.End

        /// The one at `place`.
        func site(at place: Int) -> CrossCheckSite {
            CrossCheckSite(from: names[place][0], into: names[place][1], end: end)
        }
    }

    /// System modules, which a target imports only by a cause: such an
    /// import is an item.
    private static let systemNames = ["Darwin", "Dispatch"]
    /// Names for functions, and for types from outside the package.
    private static let newNames = ["Text", "Slice"]
    /// Stands for a site's second name where the place uses none.
    private static let unused = "unused"

    /// The labels of `world`'s types that code elsewhere can name: declared
    /// types of the production targets, the functions' local ones left out.
    static func siteLabels(_ world: CrossCheckWorld) -> [String] {
        let targets = productionNames(world)
        return world.syntaxTypes.map(\.identity)
            .filter { $0.kindClass == .nominal && $0.localTo.isEmpty && targets.contains($0.module) }
            .map(world.label(of:))
    }

    /// The production targets of `world`.
    static func productionNames(_ world: CrossCheckWorld) -> [String] {
        world.targets.filter { $0.isTest == false && $0.isPlugin == false }.map(\.name)
    }

    /// The sites of `world` that could be a `place` for `cause`, the ones
    /// `chosen` asks for first: a pair of two targets three times in four, else
    /// any, and for types the end it says before the other.
    static func sites(
        _ place: CrossCheckSite.Place,
        for cause: CrossCheckCause,
        in world: CrossCheckWorld,
        _ chosen: CrossCheckCauseDraft
    ) -> [Places] {
        let end: CrossCheckSite.End = chosen.changesSource ? .from : .into
        let modules = moduleNames(place, for: cause, in: world)
        if modules.isEmpty == false {
            let sites = modules.map { Places(names: $0, end: end) }
            return chosen.prefersTargets || chosen.changesSource ? sites : sites.reversed()
        }
        let names = typeNames(place, in: world)
        return [Places(names: names, end: end), Places(names: names, end: end == .from ? .into : .from)]
    }

    /// The pairs of names for a place about targets, those of two production
    /// targets first, then a test target's, then the rest; empty for another
    /// place.
    private static func moduleNames(
        _ place: CrossCheckSite.Place,
        for cause: CrossCheckCause,
        in world: CrossCheckWorld
    ) -> [[[String]]] {
        let production = productionNames(world)
        let tests = world.targets.filter(\.isTest).map(\.name)
        let plugins = world.targets.filter(\.isPlugin).map(\.name)
        let isSystem = cause.kind == .systemModule
        let others = isSystem ? systemNames : outsideModules + [CrossCheckWorld.targetWithoutSwift]
        switch place {
        case .pair, .reexport:
            let known = isSystem ? [] : production
            return [pairs(production, known), pairs(tests, known), pairs(production + tests, others)]

        case .toolchain:
            return [pairs(production + tests, CrossCheckWorld.toolchainModules)]

        case .pluginPair:
            return [pairs(plugins, others)]

        case .testTarget:
            return [pairs(tests, [unused])]

        case .pluginTarget:
            return [pairs(plugins, [unused])]

        case .value:
            return [pairs(world.targets.map(\.name), CrossCheckWorld.valueNames)]

        default:
            return []
        }
    }

    /// The pairs of labels for a place about types.
    private static func typeNames(_ place: CrossCheckSite.Place, in world: CrossCheckWorld) -> [[String]] {
        let labels = siteLabels(world)
        switch place {
        case .owned:
            return pairs(labels, [unused])

        case .target:
            return pairs(newNames, labels)

        case .pluginSlot:
            return pairs(["Tool", "Kit", "Gear"].map { "\(pluginTarget)/\($0)" })

        case .slot:
            let busy = busyLabels(world)
            return pairs(labels.filter { busy.contains($0) == false }, alike: CrossCheckWorld.module)

        case .agreed, .closing, .longClosing:
            let busy = busyLabels(world)
            return pairs(labels.filter(busy.contains), alike: CrossCheckWorld.module)

        case .family, .nested:
            return pairs(labels) { "\(CrossCheckWorld.module(of: $0))/\(CrossCheckWorld.family(of: $0))" }

        case .crossModule:
            let modules = labels.map(CrossCheckWorld.module)
            return zip(labels, modules).flatMap { first, module in
                zip(labels, modules).filter { $0.1 != module }.map { [first, $0.0] }
            }

        default:
            return pairs(labels, alike: CrossCheckWorld.module)
        }
    }

    /// The labels of `world`'s types with an edge or a referrer.
    private static func busyLabels(_ world: CrossCheckWorld) -> Set<String> {
        let labels = world.labelsByUSR
        let named = world.syntaxEdges.flatMap { [$0.source, $0.target] }.map(world.label(of:))
        return Set(named + world.indexLinks.flatMap { [$0.source, $0.target] }.compactMap { $0.flatMap { labels[$0] } })
    }

    /// Every pair of two of `names`.
    private static func pairs(_ names: [String]) -> [[String]] {
        pairs(names) { _ in "" }
    }

    /// Every pair of two of `names` that have the same `trait`.
    private static func pairs(_ names: [String], alike trait: (String) -> String) -> [[String]] {
        let traits = names.map(trait)
        return zip(names, traits).flatMap { first, own in
            zip(names, traits).filter { $0.1 == own && $0.0 != first }.map { [first, $0.0] }
        }
    }

    /// Every pair of one of `firsts` and one of `seconds`.
    private static func pairs(_ firsts: [String], _ seconds: [String]) -> [[String]] {
        firsts.flatMap { first in seconds.map { [first, $0] } }
    }
}
