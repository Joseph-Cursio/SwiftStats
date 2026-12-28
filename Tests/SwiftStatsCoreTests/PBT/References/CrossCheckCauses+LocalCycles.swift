//
//  CrossCheckCauses+LocalCycles.swift
//  SwiftStatsCoreTests
//
//  Family group (c), second part: cycles of local types. In each of two free
//  functions two local types name each other, and the names are the same in
//  both. Each is named by a stored property, so SwiftCodeMetrics has a cycle
//  for each function, and M7 credits the property to the type around the
//  local one. Here none is, so it has the functions as containers and no
//  cycle. A method's local types give no such cycle: they are of one nesting
//  family, and "SwiftCodeMetrics leaves the whole family out"
//  (`Docs/m7b-design-v2.md` §6.3 row 12).
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about cycles of local types.
    static let localCycles = [cyclesOfLocals, cyclesOfUnnamedLocals]

    /// Both sides name the two functions, so each local type has a key of its
    /// own (§3.5), and the two cycles are two items. A free function's local
    /// type has no owner, as in `localInFreeFunction`: "no rule explains" its
    /// edge, nor the cycle that such edges alone close.
    static let cyclesOfLocals = twoCycles("cyclesOfLocals", .unclassified, naming: .usr)

    /// Neither function's record has a USR, so the two cycles have the same
    /// two keys: they are one item, whose members "several syntax types or
    /// USRs share".
    static let cyclesOfUnnamedLocals = twoCycles("cyclesOfUnnamedLocals", .identityShared, naming: .absent)

    /// The entry `name`: a cycle of two local types in each of two free
    /// functions, whose records have the USRs `naming` says.
    private static func twoCycles(
        _ name: String,
        _ kind: CrossCheckKind,
        naming: FunctionNaming
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .cycles, place: .target, kind: kind, role: .alone) { world, site in
            let module = CrossCheckWorld.module(of: site.into)
            let names = ["Local", "Mate"].map { world.fresh($0, in: module) }
            if naming.isNamed == false {
                for plain in names {
                    world.share(plain)
                    world.typeKinds[plain] = [.identityShared]
                }
            }
            for function in ["run", "walk"] {
                let key = world.addFunction(named: function, of: nil, in: module, naming: naming)
                world.addLocalCycle(of: names, in: module, localTo: key)
            }
        }
    }
}
