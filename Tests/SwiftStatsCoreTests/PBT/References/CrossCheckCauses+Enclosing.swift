//
//  CrossCheckCauses+Enclosing.swift
//  SwiftStatsCoreTests
//
//  Family group (b), fourth part: edges of a type nested in another, whose
//  kind hangs on the type or the extension around it. Each entry declares
//  the nested type, and all but the first the one around it.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about an edge of a nested type.
    static let enclosing = [
        privateFamilyMember, aliasOfEnclosingType, typeInConditionalType, typeInConditionalExtension
    ]

    /// `enum A { struct B {}; private struct Veiled { let held: B } }`. "One
    /// nesting family: SwiftCodeMetrics leaves the whole family out, M7 only
    /// ancestor and descendant." The private type is file-scoped and the
    /// other isn't; two families of one name "meet when [...] their
    /// `typeFile`s are equal or one is empty" (erratum E8).
    static let privateFamilyMember = CrossCheckCause(
        name: "privateFamilyMember",
        group: .edges,
        place: .nested,
        kind: .nestingFamily,
        role: .alone
    ) { world, site in
        guard let record = world.record(of: site.from) else {
            return
        }
        let hidden = world.fresh("\(record.name).Veiled", in: record.module) + "@\(record.file)"
        world.declare(hidden)
        world.refer(hidden, site.into, from: record.module, by: CrossCheckWorld.plain)
        world.state(.nestingFamily, .edges, .index, [hidden, site.into])
    }

    /// `struct Sender { typealias B = Other.B; struct Part { let held: B } }`.
    /// "Spelled through a typealias: SwiftCodeMetrics expands it, the index
    /// stops at the alias." The alias has the type's own name, so the edge
    /// doesn't say it was spelled through one; `Sender`'s edge of kind
    /// `typealias`, which both sides have, does (erratum E8).
    static let aliasOfEnclosingType = CrossCheckCause(
        name: "aliasOfEnclosingType",
        group: .edges,
        place: .target,
        kind: .typealiasExpansion,
        role: .alone
    ) { world, site in
        let sender = world.fresh("Sender", in: CrossCheckWorld.module(of: site.into))
        let part = "\(sender).Part"
        world.declare(sender)
        world.declare(part)
        world.agree(sender, site.into)
        world.changeSyntaxEdge(sender, site.into) { edge in
            CrossCheckWorld.edge(edge.source, edge.target, kinds: ["typealias"], isAlias: false, conditional: 0)
        }
        world.addSyntaxEdge(part, site.into)
        world.state(.typealiasExpansion, .edges, .syntax, [part, site.into])
    }

    /// `#if os(Linux) struct Gate { struct Latch { let held: B } } #endif`.
    /// "Under an `#if`: SwiftCodeMetrics reads every branch, the index only
    /// the active one." The condition is on the record of `Gate` alone,
    /// which `Latch` is under all the same.
    static let typeInConditionalType = CrossCheckCause(
        name: "typeInConditionalType",
        group: .edges,
        place: .target,
        kind: .buildConfiguration,
        role: .alone
    ) { world, site in
        let gate = world.fresh("Gate", in: CrossCheckWorld.module(of: site.into))
        let latch = "\(gate).Latch"
        for label in [gate, latch] {
            world.declare(label)
            world.dropFromIndex(label)
            world.typeKinds[label] = [.buildConfiguration]
        }
        world.putUnderCondition(gate)
        world.addSyntaxEdge(latch, site.into)
    }

    /// `#if os(Linux) extension Core.Frame { struct Nail { let held: B } }
    /// #endif`, `Frame` being `Core`'s own and always compiled:
    /// `typeInConditionalType`'s sentence, of `Nail`. Its record is named by
    /// the extension as spelled, `Core.Frame.Nail`, and the type's path is
    /// `Frame.Nail`.
    static let typeInConditionalExtension = CrossCheckCause(
        name: "typeInConditionalExtension",
        group: .edges,
        place: .target,
        kind: .buildConfiguration,
        role: .alone
    ) { world, site in
        let frame = world.fresh("Frame", in: CrossCheckWorld.module(of: site.into))
        world.declare(frame)
        let nail = world.addConditionalNested("Nail", in: frame)
        world.typeKinds[nail] = [.buildConfiguration]
        world.addSyntaxEdge(nail, site.into)
    }
}
