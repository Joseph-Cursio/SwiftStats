//
//  CrossCheckCauses+NamedLocals.swift
//  SwiftStatsCoreTests
//
//  Family group (d), third part: a type that names a local type declared in
//  its own code. M7 has that edge, and SwiftCodeMetrics, for which the local
//  type is the type's own, has nothing: "one nesting family: SwiftCodeMetrics
//  leaves the whole family out". A site's `from` is the type.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about the edge from a type to its own local type.
    static let namedLocals = [localNamedByItsOwner]

    /// `struct A { func run() -> Int { struct L { let one = 1 }; return
    /// L().one } }`. `L`'s name doesn't begin with `A`'s; its family is that
    /// of "a local type whose `localTo` record belongs to a type of the
    /// family" (§6.3 row 12).
    static let localNamedByItsOwner = CrossCheckCause(
        name: "localNamedByItsOwner",
        group: .locals,
        place: .owned,
        kind: .nestingFamily,
        role: .alone
    ) { world, site in
        guard let record = world.record(of: site.from) else {
            return
        }
        let run = world.addFunction(named: "run", of: site.from, in: record.module)
        let place = world.roomInside(record)
        let label = world.addLocal(
            world.fresh("Local", in: record.module), localTo: run, file: record.file, range: place
        )
        world.refer(site.from, label, from: record.module, by: CrossCheckWorld.plain)
        world.state(.nestingFamily, .edges, .index, [site.from, label])
    }
}
