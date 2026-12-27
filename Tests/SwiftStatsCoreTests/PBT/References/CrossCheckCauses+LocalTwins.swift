//
//  CrossCheckCauses+LocalTwins.swift
//  SwiftStatsCoreTests
//
//  Family group (d), second part: a local type in the initial value of a
//  static stored property, where the name or the line of the type around it
//  isn't that type's alone. Each entry declares the types it is about.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// The entries about an enclosing type that isn't alone.
    static let localTwins = [
        localInExtensionAbroad, localInMethodOfPrivateType, localInExtensionOfPrivateType,
        localInExtensionOfOutsideType, localInLineTwin, localBesideNamesakes, localBesideUnnamedNamesake,
        localOnTwoTypesRecord
    ]

    /// `extension Delta` in `T`'s target, where `Delta` is another target's.
    /// M7 has `Delta` to `T`, across modules. The printed meaning alone would
    /// allow `localTypePlacement` for the local type's edge, but "an extension
    /// of another target's type gives no owner, though M7 credits that type"
    /// (`Docs/m7b-results.md`, Known limits): "no rule explains it".
    static let localInExtensionAbroad = CrossCheckCause(
        name: "localInExtensionAbroad",
        group: .locals,
        place: .crossModule,
        kind: .crossModule,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let path = CrossCheckWorld.path(of: site.from)
        _ = world.addGroup(of: path, in: module)
        let around = world.addExtension(of: path, in: module)
        _ = world.addLocal(
            in: around, localTo: "\(module)::\(path).value", storing: site.into, statedAs: .unclassified
        )
        world.refer(site.from, site.into, from: module, by: CrossCheckWorld.plain)
        world.state(.crossModule, .edges, .index, site.key)
    }

    /// `private struct Quill { func run() { struct L { let t: T } } }`. A
    /// private type's key has its file (§6.2), and M7 credits that type: "its
    /// enclosing type".
    static let localInMethodOfPrivateType = CrossCheckCause(
        name: "localInMethodOfPrivateType",
        group: .locals,
        place: .target,
        kind: .localTypePlacement,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let hidden = world.fresh("Quill", in: module) + "@Sources/\(module)/Nib.swift"
        world.declare(hidden)
        if let around = world.record(of: hidden) {
            let run = world.addFunction(named: "run", of: hidden, in: module)
            let inner = CrossCheckSite(from: hidden, into: site.into, end: site.end)
            world.placeLocal(in: around, localTo: run, at: inner)
        }
    }

    /// `extension Quill` in the file of a `private struct Quill`, beside a
    /// visible `Quill` in an inactive `#if` branch of another file (the
    /// compiler takes no two that it sees together). The extension is of the
    /// type its own file declares, and M7 credits that one: "its enclosing
    /// type".
    static let localInExtensionOfPrivateType = CrossCheckCause(
        name: "localInExtensionOfPrivateType",
        group: .locals,
        place: .target,
        kind: .localTypePlacement,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let visible = world.fresh("Quill", in: module)
        world.declare(visible)
        world.putUnderCondition(visible)
        world.dropFromIndex(visible)
        world.typeKinds[visible] = [.buildConfiguration]
        let file = "Sources/\(module)/Nib.swift"
        let hidden = "\(visible)@\(file)"
        world.declare(hidden)
        let path = CrossCheckWorld.path(of: visible)
        world.addExtension(of: path, in: module, file: file, range: world.nextBlock(in: file))
        if let around = world.records.last {
            let inner = CrossCheckSite(from: hidden, into: site.into, end: site.end)
            world.placeLocal(in: around, localTo: "\(module)::\(path).value @ \(file)", at: inner)
        }
    }

    /// `extension Scratch` of a type from outside the package, in a target
    /// whose only `Scratch` is a function's local type. That one encloses
    /// nothing, and M7 has no type of the package to credit: it counts the
    /// container, as in `outsideTypeExtension`, and "no rule explains" the
    /// local type's edge. That the other `Scratch` names `T` in a method,
    /// which both sides credit to it, changes nothing.
    static let localInExtensionOfOutsideType = CrossCheckCause(
        name: "localInExtensionOfOutsideType",
        group: .locals,
        place: .target,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let start = world.addFunction(named: "start", of: nil, in: module)
        let file = "Sources/\(module)/Start.swift"
        let place = world.nextBlock(in: file)
        let scratch = world.addLocal(world.fresh("Scratch", in: module), localTo: start, file: file, range: place)
        world.agree(scratch, site.into)
        let path = CrossCheckWorld.path(of: scratch)
        _ = world.addGroup(of: path, in: module)
        let around = world.addExtension(of: path, in: module)
        _ = world.addLocal(
            in: around, localTo: "\(module)::\(path).value", storing: site.into, statedAs: .unclassified
        )
        world.addContainer("type:Outside|\(path)|", in: module, naming: site.into)
    }

    /// `enum One { struct Pair {} }; enum Two { struct Pair { … } }` on one
    /// line, the local type in the second `Pair`: "its enclosing type" is
    /// `Two.Pair`.
    static let localInLineTwin = CrossCheckCause(
        name: "localInLineTwin",
        group: .locals,
        place: .target,
        kind: .localTypePlacement,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let owners = world.declareLinePairs(in: module)
        if let around = world.records.last {
            let inner = CrossCheckSite(from: owners[1], into: site.into, end: site.end)
            world.placeLocal(in: around, localTo: "\(module)::\(around.name).value", at: inner)
        }
    }

    /// `extension Quill { … }; func make() { struct Quill {} }; struct Quill
    /// { … }` on one line, the local type in the last: "its enclosing type"
    /// is that `Quill`, whatever else of the name is before it on the line.
    /// Both sides name `make`, so its own `Quill` "is compared with that
    /// function too" (§6.2, 2026-12-27) and leaves the other alone with the
    /// key.
    static let localBesideNamesakes = beside(
        "localBesideNamesakes", .localTypePlacement, naming: .usr
    )

    /// `localBesideNamesakes` where `make`'s record has no USR: its `Quill`
    /// goes by the three-part key, which is the other's, so for the edge M7
    /// credits to that one "several syntax types or USRs share M7's identity"
    /// comes first.
    static let localBesideUnnamedNamesake = beside(
        "localBesideUnnamedNamesake", .identityShared, naming: .absent
    )

    /// `private struct Quill { … }; struct Quill { … }` on one line, the
    /// local type in a nested function of the first. A stored type has its
    /// line and no column, so both types stand on the first record, and the
    /// owner is "the one key that stands on it, and none if no key or two do"
    /// (`Docs/m7b-decisions.md`, 2026-12-10): "no rule explains" the edge of
    /// the local type, nor the private one's.
    static let localOnTwoTypesRecord = CrossCheckCause(
        name: "localOnTwoTypesRecord",
        group: .locals,
        place: .target,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        let module = CrossCheckWorld.module(of: site.into)
        let owner = world.declareLineQuills(in: module)
        guard let around = world.record(of: owner) else {
            return
        }
        let run = world.addFunction(named: "run", of: owner, in: module)
        let inner = world.addFunction(named: "inner", inside: run, in: module)
        world.refer(owner, site.into, from: module, by: CrossCheckWorld.plain)
        world.state(.unclassified, .edges, .index, [owner, site.into])
        _ = world.addLocal(in: around, localTo: inner, storing: site.into, statedAs: .unclassified)
    }

    /// The entry `name`: a local type in the initial value of a type that has
    /// two namesakes before it on its line, one of them a function's, whose
    /// record is named as `naming` says.
    private static func beside(
        _ name: String,
        _ kind: CrossCheckKind,
        naming: FunctionNaming
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .locals, place: .target, kind: kind, role: .alone) { world, site in
            let module = CrossCheckWorld.module(of: site.into)
            let quill = world.fresh("Quill", in: module)
            world.declareAfterNamesakes(quill, naming: naming)
            if let around = world.records.last {
                let inner = CrossCheckSite(from: quill, into: site.into, end: site.end)
                world.placeLocal(in: around, localTo: "\(module)::\(around.name).value", at: inner)
            }
        }
    }
}
