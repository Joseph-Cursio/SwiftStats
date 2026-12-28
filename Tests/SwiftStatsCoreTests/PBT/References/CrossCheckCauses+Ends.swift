//
//  CrossCheckCauses+Ends.swift
//  SwiftStatsCoreTests
//
//  Family group (b), second part: edges on one side because of one of their
//  types, which one side has no value for or several share a key of. The
//  site's end says which of the two types that is. The kind holds for the
//  type, so every item the type is an end of has it (§6.3.1: the first five
//  rules reach referrers and cycle members too).
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about one type of an edge.
    static let ends = [
        conditionalType, conditionalTypeOnFullLine, conditionalExtensionOnly, unindexedType, unmeasuredType,
        sharedSyntaxKey, sharedIndexKey, pluginEdges
    ]

    /// The type is declared in an inactive `#if` branch, so M7 has no row of
    /// it. "Under an `#if`: SwiftCodeMetrics reads every branch, the index
    /// only the active one."
    static let conditionalType = end("conditionalType", .buildConfiguration, .syntax, .syntaxEnd) { world, label in
        world.putUnderCondition(label)
        world.dropFromIndex(label)
    }

    /// `conditionalType` where an extension of the type and another type
    /// start on the type's line, all of them in the branch. The other types
    /// on a line don't change what the meaning says of this one.
    static let conditionalTypeOnFullLine = end(
        "conditionalTypeOnFullLine", .buildConfiguration, .syntax, .alone
    ) { world, label in
        world.crowdLine(of: label)
        world.putUnderCondition(label)
        world.dropFromIndex(label)
    }

    /// M7 has no row of the type, whose own declaration is always compiled;
    /// only an extension of it is under an `#if`. The type isn't "under an
    /// `#if`": "the type has no index row for another reason".
    static let conditionalExtensionOnly = end(
        "conditionalExtensionOnly", .noIndexValue, .syntax, .alone
    ) { world, label in
        world.addConditionalExtension(of: label)
        world.dropFromIndex(label)
    }

    /// M7 has no row of a type that is always compiled and in no plugin.
    /// "The type has no index row for another reason."
    static let unindexedType = end("unindexedType", .noIndexValue, .syntax, .syntaxEnd) { world, label in
        world.dropFromIndex(label)
    }

    /// The type joins no syntax type, so only M7 has it. "The type has no
    /// SwiftCodeMetrics value."
    static let unmeasuredType = end("unmeasuredType", .noSyntaxValue, .index, .indexEnd) { world, label in
        world.dropFromSyntax(label)
    }

    /// A free function's local type has the type's path, and the index has
    /// neither the edge nor a row for that local type, so nothing tells it
    /// apart: two syntax types share the key. "Several syntax types or USRs
    /// share M7's identity."
    static let sharedSyntaxKey = end("sharedSyntaxKey", .identityShared, .syntax, .syntaxEnd) { world, label in
        world.addLocalTwin(of: label)
    }

    /// Two USRs have the type's key, and the syntax side lacks the edge.
    /// "Several syntax types or USRs share M7's identity."
    static let sharedIndexKey = end("sharedIndexKey", .identityShared, .index, .indexEnd) { world, label in
        world.addNode(label)
    }

    /// Two types of a plugin target, one naming the other. "In a plugin
    /// target, whose units the index doesn't read."
    static let pluginEdges = CrossCheckCause(
        name: "pluginEdges",
        group: .edges,
        place: .pluginSlot,
        kind: .pluginTarget,
        role: .pluginEdge
    ) { world, site in
        for label in site.key {
            world.typeKinds[label, default: []].append(.pluginTarget)
        }
        world.addSyntaxEdge(site.from, site.into)
    }

    /// An entry that changes one type by `edit`, after which `kind` holds
    /// for it, and has its site's edge on `side` alone.
    private static func end(
        _ name: String,
        _ kind: CrossCheckKind,
        _ side: CrossCheckSide,
        _ role: CrossCheckCause.Role,
        edit: @escaping @Sendable (inout CrossCheckWorld, String) -> Void
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .edges, place: .slot, kind: kind, role: role) { world, site in
            if side == .syntax {
                world.addSyntaxEdge(site.from, site.into)
            } else {
                world.refer(
                    site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: CrossCheckWorld.plain
                )
            }
            world.typeKinds[site.changed, default: []].append(kind)
            edit(&world, site.changed)
        }
    }
}
