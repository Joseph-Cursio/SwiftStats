//
//  CrossCheckCauses+Sharing.swift
//  SwiftStatsCoreTests
//
//  Which two causes can be planted on one item, and where. Planted at one
//  such place (the first at the site, the second at the site or, when both
//  change one end, at the site turned) the item takes the earlier of the two
//  kinds in list order.
//
//  For most pairs the two meanings hold for the item together, so the order
//  decides. A cause that says how M7's references are written, or that they
//  are all in another target's code, says it of every reference. So beside
//  such a cause the other one gives up the plain mention, or the code at home,
//  that it has when planted by itself (`plantedTogether`).
//
//  Two causes that both say how the references are written are the exception,
//  and so are two of the cycles such causes close. Together their references
//  can have the one meaning and not the other: an enum's case beside a member
//  isn't "an enum case reached as `.case`" alone. The kind is still the
//  earlier one, but the rules decide it, and swapping the two in the list
//  would change nothing.
//
//  Two entries whose meanings undo each other share nothing:
//  - an `unclassified` one is the lack of a meaning, not one more;
//  - "named only as a qualifier" is false once a default argument, an
//    extension's head or an attribute names the type;
//  - so is "named in a default argument" once an attribute does: that pair
//    is `attributeName` (erratum E10, `attributeBesideOtherSites`);
//  - an import that the units mark as a system module's isn't in an inactive
//    `#if` branch (`conditionalSystemImport`);
//  - a local type in an initial value, a nested function or an extension has
//    none of the owner `localTypePlacement` needs once its enclosing type has
//    no value (`localOfUnmeasuredOwner`);
//  - an edge a plugin has no row for has none "for another reason";
//  - a path closed on both sides by one edge is one both sides hold;
//  - `conditionalReferences` counts only where no other meaning does
//    (erratum E15), while the list has its kind first.
//
//  One pair is apart though both meanings hold. A local type in a method keeps
//  its owner when the enclosing type has no value, but a type taken from the
//  syntax side has no record here to put a local type in, so the two can't be
//  planted in both orders. `localInMethodOfUnmeasuredOwner` states the pair.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// Where causes of two roles share an item.
    private struct Meeting: Sendable {
        /// The one's role.
        let first: CrossCheckCause.Role
        /// The other's.
        let second: CrossCheckCause.Role
        /// Where both hold.
        let place: CrossCheckSite.Place
    }

    /// The roles that meet.
    private static let meetings = [
        Meeting(first: .module, second: .module, place: .pair),
        Meeting(first: .pluginModule, second: .module, place: .pluginPair),
        Meeting(first: .indexEvidence, second: .indexEvidence, place: .slot),
        Meeting(first: .indexEvidence, second: .indexEnd, place: .slot),
        Meeting(first: .indexEnd, second: .indexEnd, place: .slot),
        Meeting(first: .syntaxEvidence, second: .syntaxEnd, place: .slot),
        Meeting(first: .syntaxEnd, second: .syntaxEnd, place: .slot),
        Meeting(first: .pluginEdge, second: .syntaxEvidence, place: .pluginSlot),
        Meeting(first: .pluginEdge, second: .syntaxEnd, place: .pluginSlot),
        Meeting(first: .acrossModules, second: .indexEvidence, place: .crossModule),
        Meeting(first: .acrossModules, second: .indexEnd, place: .crossModule),
        Meeting(first: .foreignHome, second: .indexEnd, place: .slot),
        Meeting(first: .family, second: .indexEvidence, place: .family),
        Meeting(first: .family, second: .indexEnd, place: .family),
        Meeting(first: .nestedRow, second: .indexEnd, place: .nested),
        Meeting(first: .closer, second: .closer, place: .closing),
        Meeting(first: .local, second: .indexEvidence, place: .owner),
        Meeting(first: .local, second: .family, place: .family),
        Meeting(first: .local, second: .indexEnd, place: .slot)
    ]

    /// The pairs of entries, by name, whose roles meet but which aren't
    /// planted on one item, for the header's reasons.
    private static let apart: [Set<String>] = [
        ["qualifierMention", "defaultArgument"], ["qualifierMention", "extensionHead"],
        ["qualifierMention", "attributeMention"], ["defaultArgument", "attributeMention"],
        ["extensionHead", "attributeMention"], ["conditionalImport", "systemImport"],
        ["pluginEdges", "unindexedType"],
        ["qualifierCycle", "attributeCycle"], ["aliasCycle", "qualifierCycle"], ["aliasCycle", "attributeCycle"],
        ["aliasCycle", "memberCycle"], ["localInMethod", "unmeasuredType"],
        ["localInInitialValue", "unmeasuredType"], ["localInNestedFunction", "unmeasuredType"],
        ["localInExtension", "unmeasuredType"]
    ]

    /// Where `first` and `second`, two entries, share an item; nil when
    /// they can't.
    static func sharedPlace(_ first: CrossCheckCause, _ second: CrossCheckCause) -> CrossCheckSite.Place? {
        guard first.name != second.name, apart.contains([first.name, second.name]) == false else {
            return nil
        }
        return meetings.first { meeting in
            (meeting.first == first.role && meeting.second == second.role)
                || (meeting.first == second.role && meeting.second == first.role)
        }?.place
    }

    /// Whether `first` and `second` can share the item at `site` of
    /// `world`. A cause that takes a type from one side needs both types
    /// idle.
    static func share(
        _ first: CrossCheckCause,
        _ second: CrossCheckCause,
        at site: CrossCheckSite,
        in world: CrossCheckWorld
    ) -> Bool {
        guard let place = sharedPlace(first, second), site.holds(place, in: world) else {
            return false
        }
        let changesEnd = [first, second].contains { $0.role == .indexEnd || $0.role == .syntaxEnd }
        return changesEnd == false || site.isIdle(in: world)
    }

    /// `world` with `first` and `second` planted on the item at `site`,
    /// which must be one they share. Where one of them says how M7's
    /// references are written, or that an extension in another target holds
    /// them, that is so of them all.
    static func plantedTogether(
        _ first: CrossCheckCause,
        _ second: CrossCheckCause,
        at site: CrossCheckSite,
        in world: CrossCheckWorld
    ) -> CrossCheckWorld {
        var planted = second.planted(in: first.planted(in: world, at: site), at: site.turned)
        if [first, second].count(where: { $0.role == .indexEvidence }) == 1 {
            planted.dropPlainMention(from: site.from, to: site.into)
        }
        if [first, second].contains(where: { $0.role == .foreignHome }) {
            planted.dropHomeCode(from: site.from, to: site.into)
        }
        return planted
    }
}
