//
//  CrossCheckCauses+LocalNames.swift
//  SwiftStatsCoreTests
//
//  Family group (d), fourth part: two local types of one name in one type.
//  M7 gives them one target and one type path, and SwiftCodeMetrics names the
//  function of each. "An index type's function is the one with the longest
//  stored USR (a subscript's getter's too) that the type's begins with. When a
//  syntax type of the same three-part key has that function's key as its
//  `localTo`, and no other USR of the key has that function, the two are
//  compared under the three-part key and the function. Every other type goes
//  by the three-part key" (`Docs/m7b-design-v2.md` §3.5, 2026-12-27).
//
//  So two such types are told apart, each with the kind it has by itself, or
//  "several syntax types or USRs share M7's identity". One that its function
//  tells apart leaves the other alone with the key, so that one shares it with
//  none either. `localsOfOneName`, two methods', is with the first part's
//  entries, and those about a cycle are in `+LocalCycles`.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about two local types of one name in one type.
    static let localNames = [
        localsOfSubscripts, localsOfUnnamedFunctions, localsOfNamedAndUnnamedFunction, localsOfNestedFunctions,
        localsOfUnnamedNestedFunction, localsOfOneFunction, localsOfInitialValues, localsNamedByTheirOwner,
        unnamedLocalsNamedByTheirOwner
    ]

    /// `localsOfOneName` in two subscripts: the USR each `L`'s begins with is
    /// its getter's, "a subscript's getter's too".
    static let localsOfSubscripts = twoLocals("localsOfSubscripts", isShared: false) { world, owner, record in
        ["first", "second"].map { name in
            world.addFunction(named: name, of: owner, in: record.module, naming: .accessor)
        }
    }

    /// `localsOfOneName` where neither method's record has a USR that its
    /// `L`'s begins with: "those in a function with no USR or an Objective-C
    /// one".
    static let localsOfUnnamedFunctions = twoLocals(
        "localsOfUnnamedFunctions", isShared: true
    ) { world, owner, record in
        [FunctionNaming.objectiveC, .absent].map { naming in
            world.addFunction(named: "run", of: owner, in: record.module, naming: naming)
        }
    }

    /// `localsOfOneName` where the second method is an Objective-C one. The
    /// first `L` is told apart, and the second is then the one type of the
    /// three-part key, on both sides.
    static let localsOfNamedAndUnnamedFunction = twoLocals(
        "localsOfNamedAndUnnamedFunction", isShared: false
    ) { world, owner, record in
        [FunctionNaming.usr, .objectiveC].map { naming in
            world.addFunction(named: "run", of: owner, in: record.module, naming: naming)
        }
    }

    /// `func run() { struct L { let t: T }; func inner() { struct L { let t:
    /// T } } }`. The inner `L`'s USR begins with both functions': "the
    /// longest" is its own.
    static let localsOfNestedFunctions = twoLocals("localsOfNestedFunctions", isShared: false) { world, owner, record in
        let run = world.addFunction(named: "run", of: owner, in: record.module, naming: .usr)
        return [run, world.addFunction(named: "inner", inside: run, in: record.module, naming: .usr)]
    }

    /// `localsOfNestedFunctions` where the inner function's record has no USR.
    /// The longest that its `L`'s begins with is `run`'s, so another "USR of
    /// the key has that function", and `run`'s `L` isn't told apart either.
    static let localsOfUnnamedNestedFunction = twoLocals(
        "localsOfUnnamedNestedFunction", isShared: true
    ) { world, owner, record in
        let run = world.addFunction(named: "run", of: owner, in: record.module, naming: .usr)
        return [run, world.addFunction(named: "inner", inside: run, in: record.module, naming: .absent)]
    }

    /// Two static values, whose initial values are "no records".
    static let localsOfInitialValues = twoLocals("localsOfInitialValues", isShared: true) { _, _, record in
        ["first", "second"].map { "\(record.module)::\(record.name).\($0)" }
    }

    /// `func run() { if … { struct L { let t: T } } else { struct L { let t: T
    /// } } }`: "two in one function", "which SCM merges". It has one type, and
    /// M7 two USRs.
    static let localsOfOneFunction = CrossCheckCause(
        name: "localsOfOneFunction",
        group: .locals,
        place: .owner,
        kind: .localTypePlacement,
        role: .alone
    ) { world, site in
        guard let record = world.record(of: site.from) else {
            return
        }
        let run = world.addFunction(named: "run", of: site.from, in: record.module, naming: .usr)
        let label = world.placeLocal(in: record, localTo: run, at: site)
        world.addLocalNamesake(of: label, in: record, localTo: run)
        world.typeKinds[label] = [.identityShared]
    }

    /// `localNamedByItsOwner` for two methods, each with an `L` of its own
    /// that it names: the type's edge to each is of "one nesting family".
    static let localsNamedByTheirOwner = named(
        "localsNamedByTheirOwner", .nestingFamily, by: [.usr, .accessor]
    )

    /// `localsNamedByTheirOwner` where neither `L` is told apart: M7's two
    /// rows from the type have one key, which the two `L`s share.
    static let unnamedLocalsNamedByTheirOwner = named(
        "unnamedLocalsNamedByTheirOwner", .identityShared, by: [.absent, .objectiveC]
    )

    /// The entry `name`: the type its site names first has a local type `L` in
    /// each of the two functions that `scopes` adds and gives, both with the
    /// stored property. The two share a key when `isShared`, and else each has
    /// its own. The type's edge touches neither `L`'s key.
    private static func twoLocals(
        _ name: String,
        isShared: Bool,
        _ scopes: @escaping @Sendable (inout CrossCheckWorld, String, CrossCheckFacts.TypeRecord) -> [String]
    ) -> CrossCheckCause {
        CrossCheckCause(
            name: name,
            group: .locals,
            place: .owner,
            kind: .localTypePlacement,
            role: .alone
        ) { world, site in
            guard let record = world.record(of: site.from) else {
                return
            }
            world.placeLocals(in: record, localTo: scopes(&world, site.from, record), at: site, isShared: isShared)
        }
    }

    /// The entry `name`: the type its site names first names a local type `L`
    /// of each of two methods, whose records are named as `namings` says.
    /// Every edge to one is of `kind`.
    private static func named(
        _ name: String,
        _ kind: CrossCheckKind,
        by namings: [FunctionNaming]
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .locals, place: .owned, kind: kind, role: .alone) { world, site in
            guard let record = world.record(of: site.from) else {
                return
            }
            let plain = world.fresh("Local", in: record.module)
            let isShared = namings.contains(where: \.isNamed) == false
            if isShared {
                world.share(plain)
                world.typeKinds[plain] = [.identityShared]
            }
            for naming in namings {
                let run = world.addFunction(named: "run", of: site.from, in: record.module, naming: naming)
                let place = world.roomInside(record)
                let label = world.addLocal(plain, localTo: run, file: record.file, range: place)
                world.referToLocals(label, from: site.from)
                world.state(.nestingFamily, .edges, .index, [site.from, label])
            }
        }
    }
}
