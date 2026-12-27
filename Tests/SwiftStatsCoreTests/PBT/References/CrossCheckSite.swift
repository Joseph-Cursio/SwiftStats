//
//  CrossCheckSite.swift
//  SwiftStatsCoreTests
//
//  Where a `CrossCheckCause` is planted: two names, and which of the two a
//  cause about one type changes. What the names mean depends on the place:
//
//  | Place | `from` | `into` |
//  |---|---|---|
//  | `pair`, `pluginPair`, `reexport`, `toolchain` | importing target | module |
//  | `value` | target | value |
//  | `testTarget`, `pluginTarget` | target | unused |
//  | `target` | a new name, for a function or an outside type | type label |
//  | `owned` | type label | unused |
//  | every other | referring type's label | referenced type's label |
//
//  `holds(in:)` says whether a world has the place. It keeps a cause off
//  facts another entry is about, so that its own kind is the item's.
//

@testable import SwiftStatsCore

/// Where a cause is planted.
struct CrossCheckSite: Hashable, Sendable, CustomStringConvertible {
    /// Which of a site's two types a cause about one type changes.
    enum End: String, CaseIterable, Sendable {
        /// The referring one.
        case from
        /// The referenced one.
        case into
    }

    /// What a site must be in its world.
    enum Place: String, CaseIterable, Sendable {
        /// Two types with an edge both sides hold.
        case agreed
        /// The two ends, last and first, of a path both sides hold, with
        /// no edge from the last to the first.
        case closing
        /// Types of two targets, with no edge.
        case crossModule
        /// Two types of one nesting family, neither in the other, no edge.
        case family
        /// `closing`, with no edge from the first to the last.
        case longClosing
        /// A type and one nested in it, no row between them.
        case nested
        /// One type.
        case owned
        /// Two types of one target and two families, with no edge.
        case owner
        /// A target that is no plugin and a module, with no pair.
        case pair
        /// A plugin target and a module, with no pair.
        case pluginPair
        /// Two types of a plugin target, neither with an edge.
        case pluginSlot
        /// A plugin target.
        case pluginTarget
        /// `pair`, the importing target importing another target.
        case reexport
        /// `owner`, neither type with any edge or referrer.
        case slot
        /// A type, and a name.
        case target
        /// A test target with no syntax edge.
        case testTarget
        /// `pair`, the module being one the toolchain implies.
        case toolchain
        /// A target and one of its values, not moved yet.
        case value
    }

    /// Its first name.
    let from: String
    /// Its second name.
    let into: String
    /// Which type a cause about one type changes.
    let end: End

    /// The label of the type a cause about one type changes.
    var changed: String {
        end == .from ? from : into
    }

    /// Its two types as an item's key.
    var key: [String] {
        [from, into]
    }

    /// Its two names and its end.
    var description: String {
        "\(from) > \(into) (\(end.rawValue))"
    }

    /// The site with its other end changed.
    var turned: Self {
        Self(from: from, into: into, end: end == .from ? .into : .from)
    }

    /// Whether `world` has this site as a `place`.
    func holds(_ place: Place, in world: CrossCheckWorld) -> Bool {
        switch place {
        case .pair, .pluginPair, .reexport, .toolchain, .testTarget, .pluginTarget, .value:
            isModulePlace(place, in: world)

        case .owned:
            world.isHeld(from)

        case .target:
            world.isHeld(into)

        case .pluginSlot:
            from != into && isIdle(in: world)
                && [from, into].allSatisfy { label in
                    world.isPlugin(CrossCheckWorld.module(of: label)) && world.syntaxIdentity(label) != nil
                }

        default:
            from != into && world.isHeld(from) && world.isHeld(into) && isTypePlace(place, in: world)
        }
    }

    /// `holds` for the places that name targets.
    private func isModulePlace(_ place: Place, in world: CrossCheckWorld) -> Bool {
        let target = world.targets.first { $0.name == from }
        let isNew = from != into && CrossCheckWorld.implicitModules.contains(into) == false
            && world.hasPair(from, into) == false
        switch place {
        case .pair:
            return target?.isPlugin == false && isNew

        case .pluginPair:
            return target?.isPlugin == true && isNew && world.targets.contains { $0.name == into } == false

        case .reexport:
            return target?.isPlugin == false && isNew && world.relay(from: from, to: into) != nil

        case .toolchain:
            return target?.isPlugin == false && isNew && CrossCheckWorld.toolchainModules.contains(into)

        case .testTarget:
            return target?.isTest == true && world.syntaxEdges.contains { $0.source.module == from } == false

        case .pluginTarget:
            return target?.isPlugin == true

        default:
            let slot = CrossCheckWorld.ValueSlot(module: from, value: into)
            return target != nil && CrossCheckWorld.valueNames.contains(into) && world.shifts[slot] == nil
        }
    }

    /// `holds` for the places that name two types both sides hold.
    private func isTypePlace(_ place: Place, in world: CrossCheckWorld) -> Bool {
        let isOneModule = CrossCheckWorld.module(of: from) == CrossCheckWorld.module(of: into)
        let isOneFamily = CrossCheckWorld.family(of: from) == CrossCheckWorld.family(of: into)
        let isNested = CrossCheckWorld.isNested(from, into)
        let isMissed = world.missedByIndex.contains(CrossCheckWorld.Arrow(source: from, target: into))
        let isFree = world.hasEdge(from, into) == false && isMissed == false
        switch place {
        case .agreed:
            return world.isAgreed(from, into)

        case .closing:
            return isFree && isOneModule && isOneFamily == false && world.hasPath(from: into, to: from)

        case .longClosing:
            return holds(.closing, in: world) && world.hasEdge(into, from) == false

        case .crossModule:
            return isFree && isOneModule == false

        case .family:
            return isFree && isOneModule && isOneFamily && isNested == false

        case .nested:
            return isNested && into.hasPrefix(from + ".") && isFree

        case .owner:
            return isFree && isOneModule && isOneFamily == false

        default:
            return holds(.owner, in: world) && isIdle(in: world)
        }
    }

    /// Whether neither of its types has an edge or a referrer.
    func isIdle(in world: CrossCheckWorld) -> Bool {
        world.isIdle(from) && world.isIdle(into)
    }
}
