//
//  CrossCheckCauses+Placement.swift
//  SwiftStatsCoreTests
//
//  Family group (b), third part: edges and referrers that the two sides
//  place or count differently, by nesting, by target, by extension or
//  because no type owns the code.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about where a reference is credited.
    static let placement = [
        crossModuleUse, foreignExtension, foreignExtensionAtHome, outsideTypeExtension, siblingTypes,
        siblingsNamedAbroad, groupSiblings, nestedReferrer, freeFunction, containerNamesUnmeasuredType
    ]
    /// Family group (b).
    static let edges = evidence + ends + placement + enclosing

    /// Code of one target names a type of another. "Across modules;
    /// SwiftCodeMetrics' `ce` is module-local." The row is from another
    /// target than the type's, so it is no `caWithinModule` referrer.
    static let crossModuleUse = CrossCheckCause(
        name: "crossModuleUse",
        group: .edges,
        place: .crossModule,
        kind: .crossModule,
        role: .acrossModules
    ) { world, site in
        world.refer(site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: CrossCheckWorld.plain)
        world.state(.crossModule, .edges, .index, site.key)
    }

    /// `extension A` in the target of `B`, which it names. M7 has `A` to
    /// `B`, whose types are of two targets: `crossModule`, which comes
    /// before `extensionPlacement` (§6.3.1, "Precedence"). SwiftCodeMetrics
    /// has the group to `B`: "an extension's members: SwiftCodeMetrics
    /// credits the extension group, the index the extended type". The row
    /// is from `B`'s own target, so each edge is a referrer too.
    static let foreignExtension = CrossCheckCause(
        name: "foreignExtension",
        group: .edges,
        place: .crossModule,
        kind: .crossModule,
        role: .alone
    ) { world, site in
        world.extendAbroad(site.from, naming: site.into)
    }

    /// `extension A` in a third target names `B`, which is of `A`'s own.
    /// SwiftCodeMetrics has no edge for it, and the two types are of one
    /// target: "an extension's members: SwiftCodeMetrics credits the
    /// extension group, the index the extended type" ("same-module ones,
    /// like `FunctionSummary → Signal` via SwiftInferTemplates, stay
    /// `extensionPlacement`", §6.3.1).
    static let foreignExtensionAtHome = CrossCheckCause(
        name: "foreignExtensionAtHome",
        group: .edges,
        place: .slot,
        kind: .extensionPlacement,
        role: .foreignHome
    ) { world, site in
        world.extendElsewhere(site.from, naming: site.into)
        world.state(.extensionPlacement, .edges, .index, site.key)
    }

    /// An extension of a type from outside the package names `B`.
    /// `extensionPlacement`'s sentence again for the group's edge and
    /// referrer. M7 has no owner for the code and counts its container
    /// (`type:<module>|<typePath>|<typeFile>`, §5.1); of the rules §6.3.1
    /// lets reach an index-only referrer only `ownerlessReferrer` is about
    /// one with no owner.
    static let outsideTypeExtension = CrossCheckCause(
        name: "outsideTypeExtension",
        group: .edges,
        place: .target,
        kind: .extensionPlacement,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let group = world.addGroup(of: site.from, in: module)
        world.addSyntaxEdge(group, site.into)
        world.state(.extensionPlacement, .edges, .syntax, [group, site.into])
        world.addContainer("type:Outside|\(site.from)|", in: module, naming: site.into)
    }

    /// `Outer.A` names `Outer.B`. "One nesting family: SwiftCodeMetrics
    /// leaves the whole family out, M7 only ancestor and descendant."
    static let siblingTypes = CrossCheckCause(
        name: "siblingTypes",
        group: .edges,
        place: .family,
        kind: .nestingFamily,
        role: .family
    ) { world, site in
        world.refer(site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: CrossCheckWorld.plain)
        world.state(.nestingFamily, .edges, .index, site.key)
    }

    /// `siblingTypes` where an extension of `Outer.A` in a third target names
    /// `Outer.B` too. `extensionPlacement` comes first in the list but is
    /// about "an extension's members", and is for a row whose code is all in
    /// one (§6.3 row 11: "`foreignTarget` and not `ownerTarget`"). That
    /// SwiftCodeMetrics "leaves the whole family out" explains both mentions.
    static let siblingsNamedAbroad = CrossCheckCause(
        name: "siblingsNamedAbroad",
        group: .edges,
        place: .family,
        kind: .nestingFamily,
        role: .alone
    ) { world, site in
        world.refer(site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: CrossCheckWorld.plain)
        world.extendElsewhere(site.from, naming: site.into)
        world.state(.nestingFamily, .edges, .index, site.key)
    }

    /// `siblingTypes` for two types nested in another target's extension of
    /// a type. They are one family by their first name, with no type of it
    /// in their target (erratum E12: "`Loose.Pin`, from `extension Loose`,
    /// belongs to the family of `struct Loose`").
    static let groupSiblings = CrossCheckCause(
        name: "groupSiblings",
        group: .edges,
        place: .owned,
        kind: .nestingFamily,
        role: .alone
    ) { world, site in
        guard let other = world.importer(of: CrossCheckWorld.module(of: site.from)) else {
            return
        }
        let path = CrossCheckWorld.path(of: site.from)
        _ = world.addGroup(of: path, in: other)
        let names = ["Note", "Tag"].map { "\(path).\($0)" }.map { world.fresh($0, in: other) }
        for name in names {
            world.declareInGroup(name, of: path)
        }
        world.refer(names[0], names[1], from: other, by: CrossCheckWorld.plain)
        world.state(.nestingFamily, .edges, .index, names)
    }

    /// `Outer` names `Outer.A`. M7 counts it as a referrer but as no edge,
    /// since "SwiftCodeMetrics leaves the whole family out, M7 only ancestor
    /// and descendant": one referrer item.
    static let nestedReferrer = CrossCheckCause(
        name: "nestedReferrer",
        group: .edges,
        place: .nested,
        kind: .nestingFamily,
        role: .nestedRow
    ) { world, site in
        world.refer(site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: CrossCheckWorld.plain)
        world.state(.nestingFamily, .referrers, .index, [site.into, site.from])
    }

    /// A free function names the type. "A free function, global or file that
    /// M7 counts as a referrer."
    static let freeFunction = CrossCheckCause(
        name: "freeFunction",
        group: .edges,
        place: .target,
        kind: .ownerlessReferrer,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let key = world.addFunction(named: site.from, of: nil, in: module)
        world.addContainer("record:\(key)", in: module, naming: site.into)
    }

    /// `freeFunction` for a type that joins no syntax type. "The type has no
    /// SwiftCodeMetrics value" holds for the type referred to, and comes
    /// before the meaning about the function.
    static let containerNamesUnmeasuredType = CrossCheckCause(
        name: "containerNamesUnmeasuredType",
        group: .edges,
        place: .target,
        kind: .noSyntaxValue,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let unread = world.fresh("Unread", in: module)
        world.declare(unread)
        world.dropFromSyntax(unread)
        world.typeKinds[unread] = [.noSyntaxValue]
        let key = world.addFunction(named: site.from, of: nil, in: module)
        world.addContainer("record:\(key)", in: module, naming: unread)
    }
}
