//
//  TypeEdgeMaskPBT+Rules.swift
//  SwiftStatsCoreTests
//
//  What every type edge row's mask must keep, whatever the recording (M7b,
//  design §5.2): `maskMatchesModel` checks it on each variant beside the
//  model, which reads the sites from the product's own classifier and so
//  can't say that a mention has one. With the one example that reaches a
//  mention whose token isn't found, and meta-tests on made rows.
//

@testable import SwiftStatsCore
import Testing

extension TypeEdgeMaskPBT {
    /// The six site bits (§5.2, errata E10 and E17).
    static let siteBits: TypeEdgeMask = [
        .siteQualifier, .siteSignature, .siteExtensionHead, .sitePlain, .siteAttributeName, .siteForeignPlain
    ]
    /// What a counted reference is, one bit at least.
    static let classBits: TypeEdgeMask = [.implicit, .typeMention, .memberCase, .member]

    /// The rules `row`'s mask breaks, in words. By erratum E17 a plain
    /// mention in an extension of the owner in another target sets
    /// `siteForeignPlain` and never `sitePlain`: so the first is there only
    /// with `foreignTarget`, which a container's row never has, and the
    /// second on an owner's row only with `ownerTarget`.
    private static func brokenRules(_ row: TypeEdges.Row) -> [String] {
        let mask = row.mask
        var broken: [(isBroken: Bool, rule: String)] = [
            (mask.contains(.typeMention) == mask.isDisjoint(with: siteBits), "a type mention exactly with a site"),
            (mask.hasReservedBits, "no reserved bit"),
            (mask.isDisjoint(with: [.sameTarget, .otherTarget]), "the container's target"),
            (mask.isDisjoint(with: classBits), "what a reference is"),
            (mask.isSuperset(of: [.nested, .edge]), "never nested and an edge"),
            (
                mask.contains(.siteForeignPlain) && mask.contains(.foreignTarget) == false,
                "a foreign plain site only with a reference abroad"
            )
        ]
        switch row.from {
        case .container:
            broken.append((
                mask.isDisjoint(with: [.ownerTarget, .foreignTarget, .edge, .nested]) == false,
                "no owner's bit on a container's row"
            ))

        case .owner:
            broken.append((mask.isDisjoint(with: [.ownerTarget, .foreignTarget]), "the owner's target"))
            broken.append((
                mask.contains(.sitePlain) && mask.contains(.ownerTarget) == false,
                "a plain site at home only with a reference at home"
            ))
        }
        return broken.filter(\.isBroken).map(\.rule)
    }

    /// Whether the mask of each of `rows` keeps §5.2's rules. Records an
    /// issue naming the rows that don't, each with the rules it breaks.
    static func checkRules(rows: [TypeEdges.Row]) -> Bool {
        let broken = rows.compactMap { row -> String? in
            let rules = brokenRules(row)
            return rules.isEmpty ? nil : "\(row.toUsr) \(row.mask.names) (\(rules.joined(separator: ", ")))"
        }
        return FunctionIdentityPBT.holds(
            [(broken.isEmpty, "breaks a mask's rules: \(broken.joined(separator: "; "))")],
            subject: "the type edge rows"
        )
    }

    @Test("with no file parsed, every type mention's row is plain, at home or abroad, and keeps the rules")
    func unparsedMentionsArePlain() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        var input = harness.input
        input.parsed = [:]
        let edges = TypeEdges(
            graph: ReferenceGraph(input),
            ownership: input.ownership,
            snapshot: harness.snapshot,
            scanned: harness.joinable
        )
        let mentions = edges.rows.filter { $0.mask.contains(.typeMention) }
        let plain: TypeEdgeMask = [.sitePlain, .siteForeignPlain]

        #expect(Self.checkRules(rows: edges.rows))
        #expect(edges.siteNotFound > 0 && mentions.isEmpty == false)
        #expect(mentions.allSatisfy { $0.mask.intersection(Self.siteBits).isSubset(of: plain) })
        #expect(mentions.contains { $0.mask.contains(.sitePlain) })
        #expect(mentions.contains { $0.mask.contains(.siteForeignPlain) })
    }

    @Test("a planted defect's made rows fail the rules")
    func ruleDefectsDetected() {
        let type = TypeIdentity(module: "M", typePath: "T", typeFile: "")
        let row = { (from: TypeEdges.Referrer, mask: TypeEdgeMask) in
            TypeEdges.Row(toUsr: "s:T", toType: type, from: from, mask: mask, file: "f.swift", line: 1, column: 1)
        }
        let owner = TypeEdges.Referrer.owner(usr: "s:O", identity: type)
        let container = TypeEdges.Referrer.container("file:f.swift")
        let placed: TypeEdgeMask = [.sameTarget, .ownerTarget]
        let abroad: TypeEdgeMask = [.sameTarget, .foreignTarget, .edge, .typeMention]

        #expect(Self.checkRules(rows: [
            row(owner, placed.union([.edge, .typeMention, .sitePlain])), row(container, [.otherTarget, .member]),
            row(owner, abroad.union(.siteForeignPlain)), row(container, [.sameTarget, .typeMention, .sitePlain]),
            row(owner, abroad.union([.ownerTarget, .sitePlain, .siteForeignPlain]))
        ]))
        PlantedDefect.expectDetected("a mention not found without a site", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(owner, placed.union([.edge, .typeMention]))])
        }
        PlantedDefect.expectDetected("a site without a mention", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(owner, placed.union([.edge, .member, .siteQualifier]))])
        }
        PlantedDefect.expectDetected("an owner's bit on a container's row", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(container, placed.union(.member))])
        }
        PlantedDefect.expectDetected("nested with edge", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(owner, placed.union([.edge, .nested, .member]))])
        }
        PlantedDefect.expectDetected("a plain mention abroad called one at home", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(owner, abroad.union(.sitePlain))])
        }
        PlantedDefect.expectDetected("a plain mention at home called one abroad", sourceLocation: #_sourceLocation) {
            Self.checkRules(rows: [row(owner, placed.union([.edge, .typeMention, .siteForeignPlain]))])
        }
    }
}
