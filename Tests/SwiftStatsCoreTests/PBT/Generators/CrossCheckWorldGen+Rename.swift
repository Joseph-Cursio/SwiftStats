//
//  CrossCheckWorldGen+Rename.swift
//  SwiftStatsCoreTests
//
//  Planted worlds of any family group with a rename of their modules and
//  types. A name is a module's or one component of a type path, and has one
//  new name wherever it stands, a type of its name in another target included,
//  since an extension finds its type by name. No two have the same new name,
//  and none is a name the world holds already.
//
//  In half the draws the new names are one start, past ASCII or not, with more
//  and more letters after it, so of any two one begins the other. A rule that
//  asks whether one text begins another, or cuts a name short, can't tell them
//  apart.
//
//  Only the modules that the design names itself keep theirs: the ones left
//  out of the comparison and the ones the toolchain implies. No new name is
//  one of those, a system module's, or one that a test or plugin target
//  has.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// The label of a case whose world has a cause.
    static let plantedLabel = "a world with a cause"
    /// The label of a case that renames a target.
    static let renamedModuleLabel = "a renamed module"
    /// The label of a case that renames part of a nested type's path.
    static let renamedNestedLabel = "a renamed nested path"
    /// The label of a case that gives a type or module a name past ASCII.
    static let pastASCIILabel = "a new name past ASCII"
    /// The label of a case in which two renamed names sort the other way round.
    static let reorderedLabel = "two names in another order"

    /// The label of a case with an edge of M7's between two families of one
    /// target, where one's new name begins the other's, and no kind that comes
    /// before a nesting family's hides what it would be taken for.
    static let nearFamiliesLabel = "an edge of two families, one name beginning the other"

    /// The label of a case with an item across modules, one of them renamed.
    static let crossingLabel = "a renamed module in an item across modules"

    /// The modules that keep their names.
    static let fixedModules = CrossCheckWorld.implicitModules.union(CrossCheckWorld.toolchainModules)
    /// How new names begin: before, between and after the old ones, in lower
    /// case, and past ASCII, with one accent in one scalar and one in two.
    private static let starts = ["Aa", "Mu", "Zz", "ko", "\u{C9}l", "E\u{301}n", "\u{65E5}\u{672C}", "\u{17D}a"]
    /// How they end. Each is the start of the next, or of others, so that some
    /// new names begin with another whole one.
    private static let endings = ["", "a", "ar", "ara", "i", "in", "ing", "o", "or"]
    /// Every new name, a start's all before the next start's.
    static let freshNames = starts.flatMap { start in endings.map { start + $0 } }
    /// The new names of one start each, for the draws in which any two are
    /// such that one begins the other.
    static let kinNames = starts.map { start in
        (0..<namePicks).map { start + String(repeating: "a", count: $0) }
    }
    /// The new names of each kind of draw: `kinNames`, and as often all of
    /// `freshNames`.
    private static let pools = kinNames + starts.map { _ in freshNames }
    /// How many numbers pick new names. More than a world has names, so each
    /// has a number of its own.
    static let namePicks = 64

    /// The family groups of the renamed worlds, each as often as it is drawn:
    /// more the more of its worlds have an item across modules
    /// (`crossingLabel`), which none of the modules' has.
    private static let renameGroups: [CrossCheckCause.Group] = [
        .cycles, .cycles, .cycles, .cycles, .edges, .edges, .edges, .locals, .locals, .locals, .modules, .modules
    ]
    /// The reaches of a rename, each as often as it is drawn: the one that
    /// leaves the modules their names, half as often as another.
    private static let renameReaches: [CrossCheckRenameCase.Reach] = [
        .nested, .modules, .modules, .half, .half, .every, .every
    ]

    /// Planted worlds of each family group, with a rename.
    static let renameCases = zip(
        drafts,
        Pick.element(of: renameGroups),
        Pick.element(of: renameReaches),
        Pick.element(of: pools),
        Gen<Int>.value(in: 0...largestPick).array(of: namePicks)
    )
    .compactMap { drafted, group, reach, pool, numbers in
        planting(drafted.1, of: group, in: drafted.0).map { planting in
            CrossCheckRenameCase(
                group: group,
                planting: planting,
                reach: reach,
                map: rename(planting.world.facts, reach, numbers, to: pool)
            )
        }
    }

    /// The modules `facts` name, less `fixedModules`, sorted.
    static func moduleNames(_ facts: CrossCheckFacts) -> [String] {
        let pairs = facts.syntaxPairs.flatMap { [$0.fromModule, $0.toModule] }
            + facts.moduleEdges.flatMap { [$0.fromModule, $0.toModule] }
            + facts.systemModules.flatMap { [$0.module, $0.systemModule] }
        return Set(facts.targets.map(\.name) + pairs).subtracting(fixedModules).sorted()
    }

    /// The type paths and record names `facts` hold.
    static func paths(_ facts: CrossCheckFacts) -> [String] {
        facts.syntaxTypes.map(\.identity.typePath) + facts.indexTypes.map(\.typePath) + facts.typeRecords.map(\.name)
    }

    /// The names in `facts` that are neither a module's nor fixed, sorted.
    static func typeNames(_ facts: CrossCheckFacts) -> [String] {
        let names = paths(facts).flatMap { $0.split(separator: ".").map(String.init) }
        return Set(names).subtracting(moduleNames(facts)).subtracting(fixedModules).sorted()
    }

    /// A rename of the names of `facts` that `reach` says, each number of
    /// `numbers` picking one name's new one from those of `fresh` not yet
    /// taken.
    static func rename(
        _ facts: CrossCheckFacts,
        _ reach: CrossCheckRenameCase.Reach,
        _ numbers: [Int],
        to fresh: [String]
    ) -> CrossCheckRenameMap {
        let modules = moduleNames(facts)
        let nested = Set(paths(facts).filter { $0.contains(".") }.flatMap { $0.split(separator: ".").map(String.init) })
        var free = fresh
        var names: [String: String] = [:]
        for (name, number) in zip(modules + typeNames(facts), numbers) {
            let new = free.remove(at: number % free.count)
            let isRenamed = switch reach {
            case .every:
                true

            case .half:
                number & 1 == 1

            case .modules:
                modules.contains(name)

            case .nested:
                nested.contains(name) && modules.contains(name) == false
            }
            names[name] = isRenamed ? new : nil
        }
        return CrossCheckRenameMap(names: names)
    }

    /// Whether `drawn` has what `nearFamiliesLabel` says.
    private static func hasNearFamilies(_ drawn: CrossCheckRenameCase) -> Bool {
        drawn.planting.world.items.contains { slot, kind in
            guard slot.family == .edges, slot.side == .index,
                  CrossCheckWorld.earliest([kind, .nestingFamily]) == .nestingFamily, kind != .nestingFamily else {
                return false
            }
            let families = slot.key.map { drawn.map.words(CrossCheckWorld.family(of: $0)) }
            let isRenamed = slot.key.contains { label in
                drawn.map.names[CrossCheckWorld.family(of: label)] != nil
            }
            return isRenamed && Set(slot.key.map(CrossCheckWorld.module)).count == 1 && families[0] != families[1]
                && (families[0].hasPrefix(families[1]) || families[1].hasPrefix(families[0]))
        }
    }

    /// The labels of `drawn`: its causes and group, how far the rename
    /// reaches, and what it renames.
    static func labels(of drawn: CrossCheckRenameCase) -> [String] {
        let facts = drawn.planting.world.facts
        let map = drawn.map
        let renamed = map.names.sorted { $0.key < $1.key }.map { Array($0.value.unicodeScalars.map(\.value)) }
        let isReordered = zip(renamed, renamed.dropFirst()).contains { $1.lexicographicallyPrecedes($0) }
        let nested = facts.syntaxTypes.map(\.identity.typePath).filter { $0.contains(".") }
        let crossing = drawn.planting.world.items.filter { $0.value == .crossModule }.flatMap(\.key.key)
        let parts: [(Bool, String)] = [
            (drawn.planting.plants.isEmpty == false, plantedLabel),
            (facts.targets.contains { map.names[$0.name] != nil }, renamedModuleLabel),
            (nested.contains { map.words($0) != $0 }, renamedNestedLabel),
            (map.names.values.contains { $0.unicodeScalars.contains { $0.isASCII == false } }, pastASCIILabel),
            (isReordered, reorderedLabel),
            (hasNearFamilies(drawn), nearFamiliesLabel),
            (crossing.contains { map.names[CrossCheckWorld.module(of: $0)] != nil }, crossingLabel)
        ]
        return parts.filter(\.0).map(\.1) + ["group \(drawn.group.rawValue)", "reach \(drawn.reach)"]
    }
}
