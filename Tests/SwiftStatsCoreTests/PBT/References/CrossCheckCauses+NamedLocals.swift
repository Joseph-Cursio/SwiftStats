//
//  CrossCheckCauses+NamedLocals.swift
//  SwiftStatsCoreTests
//
//  Family group (d), third part: a type that names a local type declared in
//  its own code. M7 has that edge, and SwiftCodeMetrics, for which the local
//  type is the type's own, has nothing: "one nesting family: SwiftCodeMetrics
//  leaves the whole family out". A site's `from` is the type.
//
//  A local type's name doesn't begin with the type's. Its family is that of
//  "a local type whose `localTo` record belongs to a type of the family or
//  (since 2026-12-25) whose row 13 owner is in it, as for a type in a stored
//  property's initial value" (§6.3 row 12). The first half gives
//  `localNamedByItsOwner`, and the second the other two.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about the edge from a type to its own local type.
    static let namedLocals = [
        localNamedByItsOwner, localInNestedFunctionNamedByItsOwner, localInInitialValueNamedByItsOwner
    ]

    /// `struct A { func run() -> Int { struct L { let one = 1 }; return
    /// L().one } }`: the record of `run`, which `L` is local to, says `A`.
    static let localNamedByItsOwner = named("localNamedByItsOwner") { world, owner, record in
        world.addFunction(named: "run", of: owner, in: record.module)
    }

    /// The same with `L` in a function nested in `run`. That function's record
    /// has no type, so `A` is the owner by the type record around `L`'s, rule
    /// 13's second step. Its third says `A` too: "the first record up the
    /// `localTo` record's `parentKey` chain with a type path".
    static let localInNestedFunctionNamedByItsOwner = named(
        "localInNestedFunctionNamedByItsOwner"
    ) { world, owner, record in
        let run = world.addFunction(named: "run", of: owner, in: record.module)
        return world.addFunction(named: "inner", inside: run, in: record.module)
    }

    /// `struct A { static let value: Int = { struct L { let one = 1 }; return
    /// L().one }() }`: no function record has the key `L` is local to, so only
    /// the second step says `A`.
    static let localInInitialValueNamedByItsOwner = named("localInInitialValueNamedByItsOwner") { _, _, record in
        "\(record.module)::\(record.name).value"
    }

    /// The entry `name`: the site's first type names a local type that is
    /// declared in its record's lines, local to what `scope` adds and gives.
    private static func named(
        _ name: String,
        _ scope: @escaping @Sendable (inout CrossCheckWorld, String, CrossCheckFacts.TypeRecord) -> String
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .locals, place: .owned, kind: .nestingFamily, role: .alone) { world, site in
            guard let record = world.record(of: site.from) else {
                return
            }
            let localTo = scope(&world, site.from, record)
            let place = world.roomInside(record)
            let label = world.addLocal(
                world.fresh("Local", in: record.module), localTo: localTo, file: record.file, range: place
            )
            world.refer(site.from, label, from: record.module, by: CrossCheckWorld.plain)
            world.state(.nestingFamily, .edges, .index, [site.from, label])
        }
    }
}
