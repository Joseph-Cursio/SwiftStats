//
//  SyntaxModuleNames.swift
//  SwiftStatsCoreTests
//
//  The names a drafted package's rendering spells (M7b, design §9.4;
//  `SyntaxModuleRendering`): each slot's simple name, each target's name,
//  and each target's C99 module name, which other targets' files import it
//  by and its description gives. The standard table spells today's names:
//  a slot is its target's prefix then its offset (`A0`), or `Bool` when the
//  draft's `Shadow` names it; the targets are `Alpha`, `Beta` and
//  `gamma-kit`, C99 `gamma_kit`. A rename renders a draft through another
//  table and leaves the draft as drawn (round 2's `SyntaxModuleEditGen`).
//  A table's C99 names are inputs, written beside their targets as
//  `swift package describe` gives them, never computed (design-v2's
//  `ModuleNameModel` row; pbt-design dropped P15), so a table describes a
//  package SwiftPM can produce only when each is the one SwiftPM derives
//  from its target's name: `c99NamesFollowTargets`.
//

@testable import SwiftStatsCore

/// The slot, target and C99 names a drafted package is rendered with.
struct SyntaxModuleNames: Sendable {
    /// Today's names: no slot renamed, the draft's own targets.
    static let standard = Self(
        targets: SyntaxModuleDraft.targetNames,
        c99Names: SyntaxModuleDraft.c99Names,
        slots: [:]
    )

    /// Each target's name, by target: its folder, and its module's name.
    let targets: [String]
    /// Each target's C99 module name, by target: what another target's
    /// file imports it by, and what its description gives as `c99name`.
    /// A table SwiftPM could produce gives each target the C99 name its
    /// name derives (`c99NamesFollowTargets`).
    let c99Names: [String]
    /// Each renamed slot's simple name, by place; a slot not here keeps
    /// its standard name. Nothing here checks the names: a renaming table
    /// must keep every path unique, and every name but two nested ones
    /// under different parents, and clear of the names the rendering also
    /// spells (design-v2 §4.2's rename vetting, `SyntaxModuleEditGen`'s).
    let slots: [Int: String]

    /// Whether each target's C99 name is the one SwiftPM derives from its
    /// name (`C99Identifier.moduleName(of:)`, what a description without a
    /// `c99name` gets: product to product, as R2.25 records it), one for
    /// each target. A table failing this describes a package SwiftPM
    /// cannot produce, though its imports and its description agree.
    var c99NamesFollowTargets: Bool {
        targets.count == c99Names.count
            && zip(targets, c99Names).allSatisfy { C99Identifier.moduleName(of: $0) == $1 }
    }

    /// The simple name of the slot at `place`: its entry in `slots`, else
    /// `SyntaxModuleDraft.platformName` when `shadowed` (the draft's
    /// `Shadow` names it), else its target's prefix then its offset.
    func slot(_ place: Int, shadowed: Bool) -> String {
        if let renamed = slots[place] {
            return renamed
        }
        let prefix = SyntaxModuleDraft.prefixes[SyntaxModuleDraft.target(of: place)]
        return shadowed ? SyntaxModuleDraft.platformName : prefix + "\(place % SyntaxModuleDraft.slotsPerTarget)"
    }
}
