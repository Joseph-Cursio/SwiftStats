//
//  CrossCheckCauses+Cycles.swift
//  SwiftStatsCoreTests
//
//  Family group (c): cycles. Each entry's site is a path both sides hold,
//  named by its last type and its first, and the entry leads from the last
//  back to the first on one side only, so that side has a cycle through the
//  path. The item takes the earliest kind among the edge items inside its
//  overlap group and its members' own (§6.3.1), which `CrossCheckWorld`
//  derives; the entry's `kind` is the one its own edit gives.
//
//  Where another cycle shares a member with the path, that side's cycles
//  are items as well, by the same derivation.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// Family group (c).
    static let cycles = [
        qualifierCycle, attributeCycle, memberCycle, aliasCycle, conditionalMemberCycle, unindexedMemberCycle,
        unmeasuredMemberCycle, sharedSyntaxKeyCycle, sharedIndexKeyCycle, crossModuleCycle, pluginCycle,
        plainMentionCycle, plainMentionInCycle, cycleBesidePlainMention, strayStoredCycle, strayCycleBesideUnmeasured
    ] + localCycles

    /// `qualifierMention` closes the path in M7.
    static let qualifierCycle = cycle("qualifierCycle", .qualifierReference, .closer) { world, site in
        world.close(site, by: [.typeMention, .siteQualifier], statedAs: .qualifierReference)
    }

    /// `attributeMention` closes the path in M7.
    static let attributeCycle = cycle("attributeCycle", .attributeName, .closer) { world, site in
        world.close(site, by: [.typeMention, .siteAttributeName], statedAs: .attributeName)
    }

    /// `inferredMember` closes the path in M7.
    static let memberCycle = cycle("memberCycle", .inferredReceiver, .closer) { world, site in
        world.close(site, by: .member, statedAs: .inferredReceiver)
    }

    /// `aliasedReferences` closes the path in the syntax side.
    static let aliasCycle = cycle("aliasCycle", .typealiasExpansion, .closer) { world, site in
        world.changeSyntaxEdge(site.from, site.into) { edge in
            CrossCheckWorld.edge(edge.source, edge.target, kinds: edge.kinds, isAlias: true, conditional: 0)
        }
        world.state(.typealiasExpansion, .edges, .syntax, site.key)
    }

    /// The path goes on through a type in an inactive `#if` branch: a
    /// member with no index row, "under an `#if`: SwiftCodeMetrics reads
    /// every branch, the index only the active one".
    static let conditionalMemberCycle = cycle("conditionalMemberCycle", .buildConfiguration, .closer) { world, site in
        let member = world.closeThrough("Guarded", site, on: .syntax, .buildConfiguration)
        world.putUnderCondition(member)
        world.dropFromIndex(member)
    }

    /// The path goes on through a type that "has no index row for another
    /// reason".
    static let unindexedMemberCycle = cycle("unindexedMemberCycle", .noIndexValue, .closer) { world, site in
        let member = world.closeThrough("Skipped", site, on: .syntax, .noIndexValue)
        world.dropFromIndex(member)
    }

    /// The path goes on through a type that "has no SwiftCodeMetrics
    /// value".
    static let unmeasuredMemberCycle = cycle("unmeasuredMemberCycle", .noSyntaxValue, .closer) { world, site in
        let member = world.closeThrough("Unread", site, on: .index, .noSyntaxValue)
        world.dropFromSyntax(member)
    }

    /// Two syntax types have one key and M7 has one USR, since it has no row
    /// of the second, a function's local type. The path leads to
    /// the one and the other leads back, so only M7 has a cycle, though by
    /// their keys both sides hold every edge. "Several syntax types or USRs
    /// share M7's identity", and the check that the edges give the cycles
    /// "is waived when a member of `U` is `identityShared`" (§6.3.1).
    static let sharedSyntaxKeyCycle = cycle("sharedSyntaxKeyCycle", .identityShared, .closer) { world, site in
        let member = world.declareShared("Shared", in: CrossCheckWorld.module(of: site.from))
        world.addLocalTwin(of: member)
        world.closeSplit(member, site, on: .syntax)
    }

    /// `sharedSyntaxKeyCycle` the other way: two USRs have one key and the
    /// syntax side has one type, so only it has a cycle.
    static let sharedIndexKeyCycle = cycle("sharedIndexKeyCycle", .identityShared, .closer) { world, site in
        let member = world.declareShared("Double", in: CrossCheckWorld.module(of: site.from))
        world.addNode(member)
        world.closeSplit(member, site, on: .index)
    }

    /// Another target's type names the path's first type, and an extension
    /// of the last one in that target names that type. "An index cycle
    /// across modules, closed by an extension of another module's type."
    static let crossModuleCycle = cycle("crossModuleCycle", .crossModuleCycle, .closer) { world, site in
        guard let other = world.importer(of: CrossCheckWorld.module(of: site.from)) else {
            return
        }
        let member = world.fresh("Partner", in: other)
        world.declare(member)
        world.refer(member, site.into, from: other, by: CrossCheckWorld.plain)
        world.state(.crossModule, .edges, .index, [member, site.into])
        world.extendAbroad(site.from, naming: member)
    }

    /// Two types of a plugin target name each other. "In a plugin target,
    /// whose units the index doesn't read."
    static let pluginCycle = CrossCheckCause(
        name: "pluginCycle",
        group: .cycles,
        place: .pluginTarget,
        kind: .pluginTarget,
        role: .alone
    ) { world, site in
        let first = world.fresh("Runner", in: site.from)
        world.declare(first)
        let second = world.fresh("Plan", in: site.from)
        world.declare(second)
        for label in [first, second] {
            world.typeKinds[label] = [.pluginTarget]
        }
        world.addSyntaxEdge(first, second)
        world.addSyntaxEdge(second, first)
    }

    /// `plainMention` closes the path in M7. An "edge item inside `U` is
    /// `unclassified`", and so is the cycle (§6.3.1, condition 2).
    static let plainMentionCycle = cycle("plainMentionCycle", .unclassified, .alone) { world, site in
        world.close(site, by: CrossCheckWorld.plain, statedAs: .unclassified)
    }

    /// `memberCycle` with a second edge of M7's, a plain mention from the
    /// first type to the last. The member explains the cycle, but condition
    /// 2 of §6.3.1 fails: it is `unclassified`.
    static let plainMentionInCycle = CrossCheckCause(
        name: "plainMentionInCycle",
        group: .cycles,
        place: .longClosing,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        world.close(site, by: .member, statedAs: .inferredReceiver)
        let across = CrossCheckSite(from: site.into, into: site.from, end: site.end)
        world.close(across, by: CrossCheckWorld.plain, statedAs: .unclassified)
    }

    /// `memberCycle` with a plain mention that leads out of the cycle, from its
    /// last type to one that names nothing. That edge isn't "inside `U`"
    /// (§6.3.1, condition 2), so the member still explains the cycle.
    static let cycleBesidePlainMention = cycle("cycleBesidePlainMention", .inferredReceiver, .alone) { world, site in
        world.close(site, by: .member, statedAs: .inferredReceiver)
        let aside = world.fresh("Aside", in: CrossCheckWorld.module(of: site.from))
        world.declare(aside)
        let outward = CrossCheckSite(from: site.from, into: aside, end: site.end)
        world.close(outward, by: CrossCheckWorld.plain, statedAs: .unclassified)
    }

    /// `memberCycle` beside a stored syntax cycle of the path's two ends
    /// that no syntax edges give. Condition 3 of §6.3.1 fails ("the cycles
    /// are reproduced"), and no member shares a key: both cycles are
    /// `unclassified`.
    static let strayStoredCycle = CrossCheckCause(
        name: "strayStoredCycle",
        group: .cycles,
        place: .longClosing,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        world.close(site, by: .member, statedAs: .inferredReceiver)
        world.looseCycles.append(site.key.sorted().compactMap { world.syntaxIdentity($0) })
    }

    /// `strayStoredCycle` beside `unmeasuredMemberCycle`. The member that
    /// "has no SwiftCodeMetrics value" is one no two types share, so condition
    /// 3 isn't waived, and both cycles are `unclassified`.
    static let strayCycleBesideUnmeasured = CrossCheckCause(
        name: "strayCycleBesideUnmeasured",
        group: .cycles,
        place: .longClosing,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        let member = world.closeThrough("Unread", site, on: .index, .noSyntaxValue)
        world.dropFromSyntax(member)
        world.looseCycles.append(site.key.sorted().compactMap { world.syntaxIdentity($0) })
    }

    /// An entry that closes the path at its site.
    private static func cycle(
        _ name: String,
        _ kind: CrossCheckKind,
        _ role: CrossCheckCause.Role,
        edit: @escaping @Sendable (inout CrossCheckWorld, CrossCheckSite) -> Void
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .cycles, place: .closing, kind: kind, role: role, edit: edit)
    }
}
