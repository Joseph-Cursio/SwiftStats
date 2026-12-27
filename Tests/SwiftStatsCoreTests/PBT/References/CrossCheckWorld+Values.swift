//
//  CrossCheckWorld+Values.swift
//  SwiftStatsCoreTests
//
//  The module values of each side of a `CrossCheckWorld` and the items they
//  give (`Docs/m7b-design-v2.md` §2.5, §6.2 2, §6.3.1, errata E13 and O3).
//  A value is classed only when the one-sided pairs that feed it, none of
//  them unclassified, explain the whole difference.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// The values compared, in §6.2's order.
    static let valueNames = ["ceAll", "cePackage", "caDirect", "caTests", "instability"]
    /// The values `instability` is made of.
    private static let instabilityParts = ["cePackage", "caDirect"]

    /// The slot of the value `value` of `module`.
    private static func slot(_ module: String, _ value: String) -> CrossCheckSlot {
        CrossCheckSlot(.moduleValues, nil, [module, value])
    }

    /// `cePackage / (caDirect + cePackage)`; nil when both are 0.
    private static func instability(_ values: [String: Double]) -> Double? {
        let used = values["cePackage"] ?? 0
        let both = used + (values["caDirect"] ?? 0)
        return both == 0 ? nil : used / both
    }

    /// The values the two sides, with the pairs `sides`, disagree on.
    func valueItems(_ sides: Sides<Arrow>) -> [CrossCheckSlot: CrossCheckKind] {
        let pairs = oneSided(.modulePairs, sides)
        var found: [CrossCheckSlot: CrossCheckKind] = [:]
        for module in targets.map(\.name) {
            let syntax = syntaxValues(of: module, from: sides.syntax)
            let index = values(of: module, from: sides.index)
            let differing = Self.valueNames.filter { syntax[$0] != index[$0] }
            for value in differing where value != "instability" {
                let gap = (syntax[value] ?? 0) - (index[value] ?? 0)
                found[Self.slot(module, value)] = kind(ofGap: gap, in: value, of: module, pairs: pairs)
            }
            if differing.contains("instability") {
                let parts = Self.instabilityParts.compactMap { found[Self.slot(module, $0)] }
                let isExplained = parts.isEmpty == false && parts.contains(.unclassified) == false
                found[Self.slot(module, "instability")] = isExplained ? Self.earliest(parts) : .unclassified
            }
        }
        return found
    }

    /// The kind of a difference of `gap` in `value` of `module`.
    private func kind(
        ofGap gap: Double,
        in value: String,
        of module: String,
        pairs: [CrossCheckSlot: CrossCheckKind]
    ) -> CrossCheckKind {
        let feeding = pairs.filter { feeds(Arrow(source: $0.key.key[0], target: $0.key.key[1]), value, of: module) }
        let explained = feeding.keys.reduce(0.0) { $0 + ($1.side == .syntax ? 1 : -1) }
        guard explained == gap, feeding.values.contains(.unclassified) == false else {
            return .unclassified
        }
        return Self.earliest(Array(feeding.values)) ?? .unclassified
    }

    /// Whether the pair `pair` counts in `value` of `module`.
    private func feeds(_ pair: Arrow, _ value: String, of module: String) -> Bool {
        switch value {
        case "ceAll":
            pair.source == module

        case "cePackage":
            pair.source == module && targets.contains { $0.name == pair.target }

        case "caDirect":
            pair.target == module && testTargets.contains(pair.source) == false

        default:
            pair.target == module && testTargets.contains(pair.source)
        }
    }

    /// The values `pairs` give `module`; `instability` is missing when it
    /// has none.
    private func values(of module: String, from pairs: Set<Arrow>) -> [String: Double] {
        var values: [String: Double] = [:]
        for name in Self.valueNames where name != "instability" {
            values[name] = Double(pairs.count { feeds($0, name, of: module) })
        }
        values["instability"] = Self.instability(values)
        return values
    }

    /// The values the syntax side stores for `module`: those of its imports,
    /// `pairs`, moved by the planted shifts.
    func syntaxValues(of module: String, from pairs: Set<Arrow>) -> [String: Double] {
        var values = values(of: module, from: pairs)
        for name in Self.valueNames where name != "instability" {
            values[name, default: 0] += Double(shifts[ValueSlot(module: module, value: name)] ?? 0)
        }
        values["instability"] = Self.instability(values)
        if let shift = shifts[ValueSlot(module: module, value: "instability")] {
            values["instability", default: 0] += Double(shift)
        }
        return values
    }
}
