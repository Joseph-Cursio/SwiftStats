//
//  CrossCheckWorldGen+Causes.swift
//  SwiftStatsCoreTests
//
//  Plants the causes a `CrossCheckCauseDraft` chooses. An entry that also
//  comes up in twos on one item is drawn less often by itself, so that each
//  entry's kind is the one its item shows about equally often.
//
//  Family group (d) has no two entries that share an item: a local type's
//  entry shares one with an entry of group (b) (`CrossCheckCauses.share`),
//  which is the only place where a cause of another group is planted.
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// The entries of a group, each as many times as its weight, and those
    /// that share an item with another entry.
    private struct Deck: Sendable {
        /// The entries drawn by themselves.
        let singles: [CrossCheckCause]
        /// The entries drawn first of two on one item, each with those it can
        /// share one with.
        let sharing: [(first: CrossCheckCause, partners: [CrossCheckCause])]

        /// The deck of `group`.
        init(_ group: CrossCheckCause.Group) {
            let entries = CrossCheckCauses.entries(of: group)
            sharing = entries.map { ($0, partners(of: $0)) }.filter { $0.partners.isEmpty == false }
            singles = entries.flatMap { entry in
                Array(repeating: entry, count: weight(of: entry.name))
            }
        }
    }

    /// Causes planted in a world, and the world after.
    private struct Planted {
        /// The causes, in the order they were planted.
        let plants: [CrossCheckPlanting.Plant]
        /// The world with them.
        let world: CrossCheckWorld
    }

    /// The entries drawn less often by themselves than `fullWeight`, each in the
    /// list whose place is how often: those that show their kind in twos on one
    /// item as well, less the more of those twos show it. Worked out from the
    /// pairs that share (`partners(of:)`), so that a group's entries are shown
    /// about equally often.
    private static let rarer: [Set<String>] = [
        [],
        [
            "conditionalType", "localInExtension", "localInInitialValue", "localInMethod", "localInNestedFunction",
            "pluginImport", "sharedIndexKey", "unmeasuredType"
        ],
        [],
        [
            "conditionalMemberCycle", "crossModuleUse", "pluginEdges", "siblingTypes", "unindexedType"
        ],
        ["unindexedMemberCycle", "unmeasuredMemberCycle"],
        ["defaultArgument", "extensionHead", "sharedIndexKeyCycle", "sharedSyntaxKey", "sharedSyntaxKeyCycle"],
        ["attributeMention", "crossModuleCycle", "qualifierMention"],
        ["attributeCycle", "enumCase", "inferredMember"]
    ]
    /// How often any other entry is drawn, but for those of the next two
    /// numbers.
    private static var fullWeight: Int {
        rarer.count
    }
    /// How often `conditionalImport` is drawn. An import that one side has
    /// between two production targets moves their `instability`, and only two
    /// of the four package shapes have room for one. This entry gives about
    /// half of those that a meaning explains.
    private static let importWeight = 22
    /// How often each of `valuesWithImports` is drawn.
    private static let valueWeight = 12
    /// The entries that give the other half.
    private static let valuesWithImports: Set<String> = ["halfFedValue", "valueBesidePair"]

    /// Each group's deck.
    private static let decks = Dictionary(
        uniqueKeysWithValues: CrossCheckCause.Group.allCases.map { ($0, Deck($0)) }
    )

    /// How often the entry `name` is drawn by itself.
    private static func weight(of name: String) -> Int {
        if name == CrossCheckCauses.conditionalImport.name {
            return importWeight
        }
        if valuesWithImports.contains(name) {
            return valueWeight
        }
        return rarer.firstIndex { $0.contains(name) } ?? fullWeight
    }

    /// The entries that can share an item with `cause`: of its group, or
    /// for a local type's of any.
    static func partners(of cause: CrossCheckCause) -> [CrossCheckCause] {
        CrossCheckCauses.all.filter { other in
            (other.group == cause.group || cause.group == .locals)
                && CrossCheckCauses.sharedPlace(cause, other) != nil
        }
    }

    /// The world of `draft` with the causes of `group` that `chosen` says;
    /// nil when one of them has no place there.
    static func planting(
        _ chosen: CrossCheckCauseDraft,
        of group: CrossCheckCause.Group,
        in draft: CrossCheckWorldDraft
    ) -> CrossCheckPlanting? {
        let base = world(draft)
        guard let deck = decks[group] else {
            return nil
        }
        let planted: Planted?
        switch chosen.shape {
        case .absent:
            planted = Planted(plants: [], world: base)

        case .one:
            planted = alone(deck.singles[chosen.first % deck.singles.count], in: base, chosen)

        case .apart:
            planted = apart(deck, in: base, chosen)

        case .together:
            planted = together(deck, in: base, chosen)
        }
        return planted.map { planted in
            CrossCheckPlanting(
                draft: draft,
                shape: chosen.shape,
                base: base,
                plants: planted.plants,
                world: planted.world
            )
        }
    }

    /// `cause` planted in `world` at the place `chosen` picks first.
    private static func alone(
        _ cause: CrossCheckCause,
        in world: CrossCheckWorld,
        _ chosen: CrossCheckCauseDraft
    ) -> Planted? {
        let places = sites(cause.place, for: cause, in: world, chosen)
        return firstPlant(of: cause, in: world, places, from: chosen.firstSite) { _ in true }
    }

    /// Two entries of `deck` planted in `world`, the second where it leaves
    /// the first one's items as they are, and where no cycle it gives meets
    /// one of the first's: two that meet are one group, with one kind. An
    /// entry of cycles must give one there: two USRs of one key can lead
    /// nowhere by a path their key has. The second is planted at `world`'s own
    /// types, so that it gives the same items by itself.
    private static func apart(
        _ deck: Deck,
        in world: CrossCheckWorld,
        _ chosen: CrossCheckCauseDraft
    ) -> Planted? {
        let cause = deck.singles[chosen.first % deck.singles.count]
        let others = deck.singles.filter { $0.name != cause.name }
        guard let first = alone(cause, in: world, chosen) else {
            return nil
        }
        let kept = first.world.items.filter { $0.key.family != .moduleValues }
        let members = cycleMembers(kept)
        let other = others[chosen.second % others.count]
        let places = sites(other.place, for: other, in: world, chosen)
        let second = firstPlant(of: other, in: first.world, places, from: chosen.secondSite) { changed in
            let items = changed.items
            let added = items.filter { kept[$0.key] == nil }
            return kept.allSatisfy { items[$0.key] == $0.value } && cycleMembers(added).isDisjoint(with: members)
                && (other.group != .cycles || cycleMembers(added).isEmpty == false)
        }
        return second.map { Planted(plants: first.plants + $0.plants, world: $0.world) }
    }

    /// The members of the cycles among `items`.
    private static func cycleMembers(_ items: [CrossCheckSlot: CrossCheckKind]) -> Set<String> {
        Set(items.keys.filter { $0.family == .cycles }.flatMap(\.key))
    }

    /// Two entries planted on one item of `world`, the first from `deck`.
    private static func together(
        _ deck: Deck,
        in world: CrossCheckWorld,
        _ chosen: CrossCheckCauseDraft
    ) -> Planted? {
        let (first, others) = deck.sharing[chosen.first % deck.sharing.count]
        let second = others[chosen.second % others.count]
        guard let place = CrossCheckCauses.sharedPlace(first, second) else {
            return nil
        }
        return picked(from: sites(place, for: first, in: world, chosen), at: chosen.firstSite) { site in
            guard CrossCheckCauses.share(first, second, at: site, in: world),
                  isPlausible(first, at: site, in: world), isPlausible(second, at: site.turned, in: world) else {
                return nil
            }
            return Planted(
                plants: [
                    CrossCheckPlanting.Plant(cause: first, site: site),
                    CrossCheckPlanting.Plant(cause: second, site: site.turned)
                ],
                world: CrossCheckCauses.plantedTogether(first, second, at: site, in: world)
            )
        }
    }

    /// `cause` planted in `world` at the first of `places`, from the one
    /// `number` picks on, whose world is decided and passes `isKept`.
    private static func firstPlant(
        of cause: CrossCheckCause,
        in world: CrossCheckWorld,
        _ places: [Places],
        from number: Int,
        _ isKept: (CrossCheckWorld) -> Bool
    ) -> Planted? {
        picked(from: places, at: number) { site in
            guard site.holds(cause.place, in: world), isPlausible(cause, at: site, in: world) else {
                return nil
            }
            let changed = cause.planted(in: world, at: site)
            guard isDecided(changed), isKept(changed) else {
                return nil
            }
            return Planted(plants: [CrossCheckPlanting.Plant(cause: cause, site: site)], world: changed)
        }
    }

    /// What `plant` gives at the first of a list of `lists` where it gives
    /// something, from the one `number` picks on and around to it, the first
    /// list's before the next one's.
    private static func picked(
        from lists: [Places],
        at number: Int,
        _ plant: (CrossCheckSite) -> Planted?
    ) -> Planted? {
        for places in lists {
            let count = places.names.count
            for step in 0..<count {
                if let planted = plant(places.site(at: (number + step) % count)) {
                    return planted
                }
            }
        }
        return nil
    }
}
