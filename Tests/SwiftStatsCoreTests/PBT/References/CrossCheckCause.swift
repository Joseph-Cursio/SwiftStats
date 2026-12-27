//
//  CrossCheckCause.swift
//  SwiftStatsCoreTests
//
//  One entry of `CrossCheckCauses`: a named edit of a `CrossCheckWorld`'s
//  facts, the family group it belongs to, the places it can be planted at,
//  and what it can share an item with.
//

@testable import SwiftStatsCore

/// A named cause of cross-check items.
struct CrossCheckCause: Sendable, CustomStringConvertible {
    /// The four family groups, one property each.
    enum Group: String, CaseIterable, Sendable {
        /// Cycles.
        case cycles
        /// Type edges and referrers.
        case edges
        /// A local type's stored properties.
        case locals
        /// Module pairs, module values and test targets.
        case modules
    }

    /// What a cause does to its item, for `CrossCheckCauses.sharedPlace`.
    enum Role: Sendable {
        /// Code of one target uses another's type.
        case acrossModules
        /// Shares no item with another cause.
        case alone
        /// Closes a path into a cycle.
        case closer
        /// Puts the two types in one nesting family.
        case family
        /// An extension in another target names its type's own module.
        case foreignHome
        /// Changes one end of an item M7 has.
        case indexEnd
        /// Says how M7's references are written.
        case indexEvidence
        /// Puts a local type in the referring type.
        case local
        /// A pair of a target that is no plugin.
        case module
        /// A type refers to one nested in it.
        case nestedRow
        /// Edges of a plugin target's types.
        case pluginEdge
        /// A pair of a plugin target.
        case pluginModule
        /// Changes one end of an item the syntax side has.
        case syntaxEnd
        /// Says how the syntax side's references are written.
        case syntaxEvidence
    }

    /// Its name in the catalogue.
    let name: String
    /// Its family group.
    let group: Group
    /// Where it can be planted.
    let place: CrossCheckSite.Place
    /// The kind of the item at its site.
    let kind: CrossCheckKind
    /// What it does to that item.
    let role: Role
    /// The edit, with the kinds it states.
    let edit: @Sendable (inout CrossCheckWorld, CrossCheckSite) -> Void

    /// Its name.
    var description: String {
        name
    }

    /// `world` with this cause planted at `site`, which must be one of its
    /// place's.
    func planted(in world: CrossCheckWorld, at site: CrossCheckSite) -> CrossCheckWorld {
        var changed = world
        edit(&changed, site)
        return changed
    }
}
