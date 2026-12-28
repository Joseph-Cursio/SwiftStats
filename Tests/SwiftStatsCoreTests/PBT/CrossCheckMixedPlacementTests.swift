//
//  CrossCheckMixedPlacementTests.swift
//  SwiftStatsCoreTests
//
//  Two causes on one row of M7's (M7b PBT round 2, issue 174). A type names
//  another in its own target only where SwiftCodeMetrics doesn't read it, or
//  uses it without naming it, and an extension of the type in another target
//  names it plainly:
//
//      struct Shelf { func take(_ kind: Any.Type = Lamp.self) {} }  // Core
//      extension Shelf { func light(_ lamp: Lamp) {} }              // Ext
//
//  SwiftCodeMetrics has no edge from either, and each has a meaning:
//  `signatureExpression` for the first and `extensionPlacement` for the
//  second. The row's mask says that the plain mention is the one abroad
//  (design erratum E17), so the item is `extensionPlacement`, the earlier of
//  the two in the list. Until 2026-12-28 the mask didn't, and the item was
//  `unclassified`. Scans of small packages give the same for all seven ways
//  below. For an extension's head that is the generic argument form,
//  `extension Box<Lamp>`: a `where` clause in the forms tried is an edge of
//  SwiftCodeMetrics' too.
//
//  A plain mention at home that SwiftCodeMetrics has no edge for is something
//  no rule explains, whatever is abroad.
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

    /// The two together have the kind that comes first in the list.
    @Test("a mention at home and one abroad together are extensionPlacement", arguments: home)
    func mixedPlacementHasAKind(_ name: String) {
        #expect(Self.kind(of: [name, "foreignExtensionAtHome"]) == .extensionPlacement)
    }

    /// The extension abroad doesn't hide a plain mention at home.
    @Test("a plain mention at home stays unclassified beside one abroad")
    func plainMentionAtHomeIsNotHidden() {
        #expect(Self.kind(of: ["plainMention", "foreignExtensionAtHome"]) == .unclassified)
    }
}
