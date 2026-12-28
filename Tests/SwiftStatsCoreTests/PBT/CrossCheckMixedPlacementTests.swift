//
//  CrossCheckMixedPlacementTests.swift
//  SwiftStatsCoreTests
//
//  A shape on which the cross-check's printed meanings and its rules
//  disagree (M7b PBT round 2), so `CrossCheckCauses` has no entry for it. A
//  type names another in its own target only where SwiftCodeMetrics doesn't
//  read it, or uses it without naming it, and an extension of the type in
//  another target names it plainly:
//
//      struct Shelf { func take(_ kind: Any.Type = Lamp.self) {} }  // Core
//      extension Shelf { func light(_ lamp: Lamp) {} }              // Ext
//
//  SwiftCodeMetrics has no edge from either, and each has a meaning:
//  `signatureExpression` for the first and `extensionPlacement` for the
//  second. M7's one row holds both, and its mask doesn't say which mention
//  was where. Rule 11 wants `foreignTarget` without `ownerTarget`, and the
//  other rules allow no plain mention, so the item is `unclassified`. Scans
//  of small packages give the same for all seven ways below. For an
//  extension's head that is the generic argument form, `extension Box<Lamp>`:
//  a `where` clause in the forms tried is an edge of SwiftCodeMetrics' too.
//
//  The owner ruled on 2026-12-26 that this stays as it is: a Known limit
//  (`Docs/m7b-results.md`, issue 174). So the shape is pinned as a known issue.
//

@testable import SwiftStatsCore
import Testing

/// Pins one type named at home and in an extension abroad.
@Suite("Cross-check: a type named at home and abroad")
struct CrossCheckMixedPlacementTests {
    /// The ways to refer to a type at home that SwiftCodeMetrics has no edge
    /// for, each an entry of `CrossCheckCauses`.
    static let home = [
        "qualifierMention", "defaultArgument", "extensionHead", "attributeMention", "inferredMember", "enumCase",
        "implicitReference"
    ]

    /// Two types of one target that have nothing else.
    private static let site = CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)

    /// The kind the cross-check gives the edge at `site` once the entries
    /// `names` are planted there; nil when it gives no such item.
    private static func kind(of names: [String]) -> CrossCheckKind? {
        let world = names.reduce(CrossCheckWorld.sample) { world, name in
            CrossCheckCausesTests.cause(name).map { $0.planted(in: world, at: site) } ?? world
        }
        let slot = CrossCheckSlot(.edges, .index, site.key)
        return CrossCheck.make(world.facts).items.first { CrossCheckSlot(of: $0) == slot }?.kind
    }

    /// Each half alone has the kind its entry states.
    @Test("one mention, at home or abroad, has the kind its entry states", arguments: home + ["foreignExtensionAtHome"])
    func halfHasItsKind(_ name: String) {
        #expect(Self.kind(of: [name]) == CrossCheckCausesTests.cause(name)?.kind)
    }

    /// The two together have a kind of the list.
    @Test("a mention at home and one abroad together have a kind", arguments: home)
    func mixedPlacementHasAKind(_ name: String) {
        let kind = Self.kind(of: [name, "foreignExtensionAtHome"])
        #expect(kind != nil)
        withKnownIssue("no rule reads a mask of mentions at home and abroad") {
            #expect(kind != .unclassified)
        }
    }
}
