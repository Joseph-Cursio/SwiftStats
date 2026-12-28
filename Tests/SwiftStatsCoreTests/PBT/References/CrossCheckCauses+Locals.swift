//
//  CrossCheckCauses+Locals.swift
//  SwiftStatsCoreTests
//
//  Family group (d): a local type's stored property. "A local type's stored
//  properties: SwiftCodeMetrics credits the local type, M7 its enclosing
//  type." So the syntax side has the edge from the local type and M7 the
//  one from the type the code lies in, each with its referrer, and both are
//  `localTypePlacement`. The meaning needs an enclosing type that M7
//  credits: where the code lies in none of the package's, M7 has only a
//  container, and nothing explains the local type's edge.
//
//  A site's `from` is the enclosing type and its `into` the property's.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// Family group (d).
    static let locals = [
        localInMethod, localInInitialValue, localInNestedFunction, localInLocalType, localInExtension,
        localOfNamedOwner, localNamedAbroad,
        aliasedLocal, localsOfOneName, localOfUnmeasuredOwner, localInMethodOfUnmeasuredOwner,
        localMissedByIndex, localInFreeFunction
    ] + localTwins + namedLocals + localNames

    /// `struct A { func run() { struct L { let t: T } } }`.
    static let localInMethod = local("localInMethod", .owner, .local) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        world.placeLocal(in: record, localTo: run, at: site)
    }

    /// `struct A { static let value: Int = { struct L { let t: T }; return 1
    /// }() }`: no function record has the key the local type is local to.
    static let localInInitialValue = local("localInInitialValue", .owner, .local) { world, site, record in
        world.placeLocal(in: record, localTo: "\(record.module)::\(record.name).value", at: site)
    }

    /// `struct A { func run() { func inner() { struct L { let t: T } } } }`:
    /// the nested function's record has no type, and its parent's has.
    static let localInNestedFunction = local("localInNestedFunction", .owner, .local) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        let inner = world.addFunction(named: "inner", inside: run, in: record.module)
        world.placeLocal(in: record, localTo: inner, at: site)
    }

    /// `localInNestedFunction` with the property in a type nested in the local
    /// one: `struct L { struct Deep { let t: T } }`. Both are local to the
    /// nested function, so the innermost type around them that isn't local is
    /// `A`: "M7 its enclosing type".
    static let localInLocalType = local("localInLocalType", .owner, .alone) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        let inner = world.addFunction(named: "inner", inside: run, in: record.module)
        let outer = world.fresh("Local", in: record.module)
        let deep = "\(outer).Deep"
        let labels = [outer, deep].map { label in
            let around = label == deep ? world.records.last ?? record : record
            return world.addLocal(label, localTo: inner, file: record.file, range: world.roomInside(around))
        }
        world.refer(site.from, site.into, from: record.module, by: CrossCheckWorld.plain)
        world.state(.localTypePlacement, .edges, .index, site.key)
        world.store(site.into, in: labels[1], statedAs: .localTypePlacement)
    }

    /// `localInInitialValue` in an `extension A` of `A`'s own target, whose
    /// record is the one around the local type.
    static let localInExtension = local("localInExtension", .owner, .local) { world, site, record in
        let around = world.addExtension(of: record.name, in: record.module)
        world.placeLocal(in: around, localTo: "\(record.module)::\(record.name).value", at: site)
    }

    /// `localInMethod` where `A` names `T` itself and both sides have that
    /// edge. M7 credits the property to `A` all the same, so the local
    /// type's edge is explained and there is no item of `A`.
    static let localOfNamedOwner = local("localOfNamedOwner", .agreed, .alone) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        _ = world.addLocal(in: record, localTo: run, storing: site.into, statedAs: .localTypePlacement)
    }

    /// `localInMethod` where an extension of `A` in a third target names `T`
    /// too. The local type explains `A`'s edge whatever else is behind it:
    /// "no mask bit is read" (§6.3 row 13).
    static let localNamedAbroad = local("localNamedAbroad", .owner, .alone) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        world.placeLocal(in: record, localTo: run, at: site)
        world.extendElsewhere(site.from, naming: site.into)
    }

    /// `localInMethod` with the property's type spelled through an alias.
    /// `typealiasExpansion` holds too and is later in the list.
    static let aliasedLocal = local("aliasedLocal", .owner, .alone) { world, site, record in
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        let label = world.placeLocal(in: record, localTo: run, at: site)
        world.changeSyntaxEdge(label, site.into) { edge in
            CrossCheckWorld.edge(edge.source, edge.target, kinds: edge.kinds, isAlias: true, conditional: 0)
        }
        world.state(.typealiasExpansion, .edges, .syntax, [label, site.into])
    }

    /// Two methods of `A` each have a local type `L` with the property, and
    /// both sides name the methods. "The two are compared under the three-part
    /// key and the function" (§3.5, 2026-12-27), so each `L` is one type on
    /// each side, and its edge has the kind it has by itself. `+LocalNames` has
    /// the same where the methods aren't named.
    static let localsOfOneName = local("localsOfOneName", .owner, .alone) { world, site, record in
        let functions = ["run", "walk"].map { name in
            world.addFunction(named: name, of: site.from, in: record.module, naming: .usr)
        }
        world.placeLocals(in: record, localTo: functions, at: site, isShared: false)
    }

    /// `localInNestedFunction` where SwiftCodeMetrics has no value of `A`: no
    /// syntax type stands on the record around `L`. `A`'s edge is "the type
    /// has no SwiftCodeMetrics value". `L`'s has no owner to explain it,
    /// though M7 credits `A`: when a type's record is the innermost one, the
    /// owner is "the one key that stands on it, and none if no key or two do"
    /// (`Docs/m7b-decisions.md`, 2026-12-10). The second of two local types
    /// that share a name is such an `A` in a scan when the initial value it is
    /// in isn't found by its place (`Docs/m7b-results.md`, Known limits). A type
    /// nested in `extension Core.Frame` has the same two kinds in a scan, since
    /// M7 and SwiftCodeMetrics name it apart.
    static let localOfUnmeasuredOwner = CrossCheckCause(
        name: "localOfUnmeasuredOwner",
        group: .locals,
        place: .slot,
        kind: .noSyntaxValue,
        role: .alone
    ) { world, site in
        guard let record = world.record(of: site.from) else {
            return
        }
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        let inner = world.addFunction(named: "inner", inside: run, in: record.module)
        world.refer(site.from, site.into, from: record.module, by: CrossCheckWorld.plain)
        _ = world.addLocal(in: record, localTo: inner, storing: site.into, statedAs: .unclassified)
        world.dropFromSyntax(site.from)
        world.typeKinds[site.from] = [.noSyntaxValue]
    }

    /// `localInMethod` where SwiftCodeMetrics has no value of `A`. `A`'s edge
    /// is "the type has no SwiftCodeMetrics value". The method's record still
    /// says that `L` is in `A`, which M7 credits, so `L`'s edge is
    /// `localTypePlacement`: the owner is "the `localTo` record's type" first
    /// (`Docs/m7b-decisions.md`, 2026-12-10). A type nested in `extension
    /// Core.Frame` is such an `A` in a scan: M7 keeps the module's name in its
    /// path.
    static let localInMethodOfUnmeasuredOwner = CrossCheckCause(
        name: "localInMethodOfUnmeasuredOwner",
        group: .locals,
        place: .slot,
        kind: .noSyntaxValue,
        role: .alone
    ) { world, site in
        guard let record = world.record(of: site.from) else {
            return
        }
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        world.refer(site.from, site.into, from: record.module, by: CrossCheckWorld.plain)
        _ = world.addLocal(in: record, localTo: run, storing: site.into, statedAs: .localTypePlacement)
        world.dropFromSyntax(site.from)
        world.typeKinds[site.from] = [.noSyntaxValue]
    }

    /// `localInMethod` where M7 has no edge of `A`. That "M7 [credits] its
    /// enclosing type" is false, so for the local type's edge "no rule
    /// explains it". A second local type of `A` that names `T` would make it
    /// true, so none is planted there.
    static let localMissedByIndex = CrossCheckCause(
        name: "localMissedByIndex",
        group: .locals,
        place: .owner,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        if let record = world.record(of: site.from) {
            let run = world.addFunction(named: "run", of: site.from, in: record.module)
            _ = world.addLocal(in: record, localTo: run, storing: site.into, statedAs: .unclassified)
            world.missedByIndex.insert(CrossCheckWorld.Arrow(source: site.from, target: site.into))
        }
    }

    /// `func free() { struct L { let t: T } }`. No type is around `L`, so M7
    /// credits the property to no "enclosing type" and counts the function:
    /// "a free function, global or file that M7 counts as a referrer". For
    /// the local type's own edge "no rule explains it".
    static let localInFreeFunction = CrossCheckCause(
        name: "localInFreeFunction",
        group: .locals,
        place: .target,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let key = world.addFunction(named: site.from, of: nil, in: module)
        world.addFreeLocal(localTo: key, storing: site.into)
        world.addContainer("record:\(key)", in: module, naming: site.into)
    }

    /// An entry that puts a local type in the type its site names first.
    private static func local(
        _ name: String,
        _ place: CrossCheckSite.Place,
        _ role: CrossCheckCause.Role,
        edit: @escaping @Sendable (inout CrossCheckWorld, CrossCheckSite, CrossCheckFacts.TypeRecord) -> Void
    ) -> CrossCheckCause {
        CrossCheckCause(
            name: name,
            group: .locals,
            place: place,
            kind: .localTypePlacement,
            role: role
        ) { world, site in
            if let record = world.record(of: site.from) {
                edit(&world, site, record)
            }
        }
    }
}
