//
//  CrossCheckWorldGen+Labels.swift
//  SwiftStatsCoreTests
//
//  What a drawn planting holds, by name, for the census and the properties'
//  antecedents. Each label comes from the decision that made the case: an
//  entry's from having been planted, a world's part from its draft, and a
//  site's from the names it was planted at. None is read from the items.
//
//  An entry's own label says that its item shows its kind. Of two entries on
//  one item the later kind is hidden by the earlier, so that entry's kind
//  isn't tested there, and it has a label of its own (`hiddenLabel(_:)`).
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// The label of a draw with no cause.
    static let noCauseLabel = "no cause"
    /// The label of a draw with one cause.
    static let oneCauseLabel = "one cause"
    /// The label of a draw with two causes on different items.
    static let apartLabel = "two causes apart"
    /// The label of a draw with two causes on one item.
    static let togetherLabel = "two causes on one item"

    /// The label of a draw in which a production target's one-sided import of
    /// another is what changes its own `instability`.
    static let ownInstabilityLabel = "instability moved by the target's own import"
    /// The label of one in which such an import changes the `instability` of the
    /// target it names.
    static let importedInstabilityLabel = "instability moved by an import of the target"

    /// The label of the entry `name` planted where an earlier kind hides
    /// its own.
    static func hiddenLabel(_ name: String) -> String {
        "hidden: \(name)"
    }

    /// The labels of `planting`: its shape, its entries, its world's parts
    /// and what its sites are.
    static func labels(_ planting: CrossCheckPlanting) -> Set<String> {
        let shown = shownEntries(planting)
        let names = planting.plants.map(\.cause.name).map { shown.contains($0) ? $0 : hiddenLabel($0) }
        return Set(
            [shapeLabel(planting.shape)] + names + worldLabels(planting.draft) + siteLabels(planting)
                + instabilityLabels(planting)
        )
    }

    /// The entries of `planting` whose kind its item shows: all of them,
    /// less the one of two on one item that the earlier kind hides.
    static func shownEntries(_ planting: CrossCheckPlanting) -> Set<String> {
        let causes = planting.plants.map(\.cause)
        guard planting.shape == .together else {
            return Set(causes.map(\.name))
        }
        let shown = CrossCheckWorld.earliest(causes.map(\.kind))
        return Set(causes.filter { $0.kind == shown }.map(\.name))
    }

    /// The label of `shape`.
    private static func shapeLabel(_ shape: CrossCheckCauseDraft.Shape) -> String {
        switch shape {
        case .absent:
            noCauseLabel

        case .one:
            oneCauseLabel

        case .apart:
            apartLabel

        case .together:
            togetherLabel
        }
    }

    /// The labels of the world `draft` describes.
    private static func worldLabels(_ draft: CrossCheckWorldDraft) -> [String] {
        let crowd = draft.crowd
        let steps = stepNamings(draft)
        let parts: [(Bool, String)] = [
            (draft.package.shape != .pair, "world: three production targets"),
            (draft.package.shape == .pair, "world: two production targets"),
            (draft.package.shape == .twoBases, "world: two targets that import no other"),
            (listsImporterFirst(draft), "world: a target listed before one it imports"),
            (crowd.twins > 0, "world: a type path in two targets"),
            (crowd.grouped > 0, "world: a type nested in an extension group"),
            (crowd.line == .two, "world: two types on one line"),
            (crowd.line == .extended, "world: an extension on its type's line"),
            (crowd.hasHidden, "world: a private type in another's file"),
            (crowd.hasGuarded, "world: an extension under an #if"),
            (crowd.locals > 0, "world: a method's local type"),
            (crowd.locals > 1, "world: two local types of one name"),
            (crowd.locals > 1 && steps.contains(where: \.isNamed) == false, "world: two local types that share a key"),
            (steps.contains { $0.isNamed == false }, "world: a local type whose function has no Swift USR"),
            (steps.first == .accessor, "world: a local type named by an accessor's USR"),
            (draft.base.loop != .absent, "world: a cycle on both sides"),
            (draft.base.isPathNested, "world: a nested type with edges"),
            (holds(.ownImport, draft) || holds(.implicitImport, draft), "world: an excluded import"),
            (holds(.shimImport, draft), "world: an import of a target with no Swift source"),
            (holds(.farFunction, draft), "world: a function of another target as a referrer")
        ]
        return parts.filter(\.0).map(\.1)
    }

    /// Whether a production target of `draft` is listed before one it
    /// imports.
    private static func listsImporterFirst(_ draft: CrossCheckWorldDraft) -> Bool {
        let places = layers(draft).map { listedNames.firstIndex(of: $0) ?? listedNames.count }
        return layerImports(draft.package.shape).contains { places[$0.importer] < places[$0.imported] }
    }

    /// Which target's `instability` a one-sided import between two production
    /// targets changes, for each such import that a meaning explains. Neither
    /// of the two imports the other. In the shape of two bases the importer has
    /// an importer and no import, so its own goes from 0; in a fork it imports
    /// one and has no importer, so its own stays 1 and the other's falls.
    private static func instabilityLabels(_ planting: CrossCheckPlanting) -> [String] {
        let targets = productionNames(planting.base)
        let isMoved = planting.plants.contains { plant in
            [.pair, .reexport].contains(plant.cause.place) && plant.cause.kind != .unclassified
                && targets.contains(plant.site.from) && targets.contains(plant.site.into)
        }
        guard isMoved else {
            return []
        }
        switch planting.draft.package.shape {
        case .twoBases:
            return [ownInstabilityLabel]

        case .fork:
            return [importedInstabilityLabel]

        case .chain, .pair:
            return []
        }
    }

    /// The labels of what the causes were planted at.
    private static func siteLabels(_ planting: CrossCheckPlanting) -> [String] {
        let sites = planting.plants.map(\.site)
        let names = sites.flatMap(\.key)
        let paths = names.filter { $0.contains("/") }.map(CrossCheckWorld.path)
        let twins = [pathLabels(planting.draft)[0], idleLabels(planting.draft)[0]]
            .prefix(planting.draft.crowd.twins).map(CrossCheckWorld.path)
        let targets = Set(productionNames(planting.base))
        let isWidened = planting.draft.base.loop == .joined && planting.plants.contains { plant in
            plant.cause.group == .cycles && loopNames.contains(CrossCheckWorld.path(of: plant.site.from))
        }
        let pairs = planting.plants.filter { [.pair, .reexport, .toolchain].contains($0.cause.place) }.map(\.site)
        let parts: [(Bool, String)] = [
            (paths.contains { twins.contains($0) }, "site: a type path in two targets"),
            (paths.contains { $0.contains(".") }, "site: a nested type"),
            (paths.contains { $0.hasPrefix("Outer.S") }, "site: a type nested in an extension group"),
            (planting.draft.crowd.line != .absent && paths.contains { lineNames.contains($0) }, "site: a shared line"),
            (names.contains { CrossCheckWorld.typeFile(of: $0).isEmpty == false }, "site: a private type"),
            (isWidened, "site: widens a cycle on both sides"),
            (pairs.contains { targets.contains($0.into) }, "site: a pair of two targets"),
            (pairs.count > 1 && Set(pairs.map(\.from)).count == 1, "site: two pairs of one importer")
        ]
        return parts.filter(\.0).map(\.1)
    }
}
