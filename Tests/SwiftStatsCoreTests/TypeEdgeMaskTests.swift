@testable import SwiftStatsCore
import Testing

/// The index's type-edge rows on the recorded fixtures (M7b, design §5.1–
/// §5.4, §9.2 `TypeEdgeMaskTests`), built straight from `reader.json` and a
/// measured copy (`CouplingHarness`), in memory as step 6a keeps them. The
/// masks and first positions were checked by hand against the fixtures'
/// source.
@Suite("Type-edge masks")
struct TypeEdgeMaskTests {
    /// One expected row: the referenced type, the referrer, the mask's bit
    /// names and the first reference.
    private struct Expected {
        /// `module.typePath` of the referenced type.
        let referenced: String
        /// `module.typePath` of the owner, or the container's description.
        let from: String
        /// The mask's bit names, in bit order.
        let mask: String
        /// `file:line:column` of the first reference.
        let first: String
    }

    /// The Coupling fixture's `CouplingCore` sources.
    private static let core = "Sources/CouplingCore/"

    /// The rows checked by hand, each a §9.1 case or a placement bit.
    private static let expected: [Expected] = [
        // Qualifier `A.B` in a type, on BOM line 1 too, with and without a
        // member reached through an inferred receiver; through a typealias.
        Expected(
            referenced: "CouplingCore.Shop",
            from: "CouplingCore.Checkout",
            mask: "edge sameTarget ownerTarget typeMention siteQualifier",
            first: core + "Edges.swift:19:15"
        ),
        Expected(
            referenced: "CouplingCore.Shop",
            from: "CouplingCore.CheckoutTwo",
            mask: "edge sameTarget ownerTarget typeMention siteQualifier member",
            first: core + "Edges.swift:26:15"
        ),
        Expected(
            referenced: "CouplingCore.Shop",
            from: "CouplingCore.BOMType",
            mask: "edge sameTarget ownerTarget typeMention siteQualifier",
            first: core + "Bom.swift:1:39"
        ),
        Expected(
            referenced: "CouplingCore.Registry",
            from: "CouplingCore.Archive",
            mask: "edge sameTarget ownerTarget typeMention siteQualifier member",
            first: core + "Edges.swift:98:16"
        ),
        // `A.f()` and `A.case` aren't qualifiers.
        Expected(
            referenced: "CouplingCore.Meter",
            from: "CouplingCore.Receivers",
            mask: "edge sameTarget ownerTarget typeMention sitePlain member",
            first: core + "Receivers.swift:26:62"
        ),
        Expected(
            referenced: "CouplingCore.Mode",
            from: "CouplingCore.Gearbox",
            mask: "edge sameTarget ownerTarget typeMention sitePlain memberCase",
            first: core + "Resolution.swift:18:19"
        ),
        // A default argument; an extension's generic argument and `where`
        // clause, for an owner and for a container with no owner.
        Expected(
            referenced: "CouplingCore.Defaults",
            from: "CouplingCore.Gate",
            mask: "edge sameTarget ownerTarget implicit typeMention siteSignature member",
            first: core + "Edges.swift:50:32"
        ),
        Expected(
            referenced: "CouplingCore.Badge",
            from: "CouplingCore.Holder",
            mask: "edge sameTarget ownerTarget typeMention siteExtensionHead",
            first: core + "Edges.swift:82:18"
        ),
        Expected(
            referenced: "CouplingCore.Token",
            from: "CouplingCore.Wrapper",
            mask: "edge sameTarget ownerTarget typeMention siteExtensionHead",
            first: core + "Edges.swift:65:36"
        ),
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "type:CouplingCore|Array|",
            mask: "sameTarget typeMention siteExtensionHead",
            first: core + "Extensions.swift:35:34"
        ),
        // Reference classes without a type mention.
        Expected(
            referenced: "CouplingCore.Mode",
            from: "CouplingCore.Engine",
            mask: "edge sameTarget ownerTarget memberCase",
            first: core + "Resolution.swift:35:15"
        ),
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "CouplingCore.Report",
            mask: "edge sameTarget ownerTarget implicit member",
            first: core + "Resolution.swift:6:23"
        ),
        Expected(
            referenced: "CouplingCore.Flag",
            from: "CouplingCore.Settings",
            mask: "edge sameTarget ownerTarget implicit",
            first: core + "Resolution.swift:69:20"
        ),
        // Targets: another target's owner; a foreign extension of the
        // owner, to a type of its module and of the extension's.
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "CouplingExt.Auditor",
            mask: "edge otherTarget ownerTarget typeMention sitePlain",
            first: "Sources/CouplingExt/Auditor.swift:6:24"
        ),
        Expected(
            referenced: "CouplingCore.Shop",
            from: "CouplingCore.Ledger",
            mask: "edge otherTarget foreignTarget typeMention member siteForeignPlain",
            first: "Sources/CouplingExt/Ledger+Stock.swift:7:41"
        ),
        Expected(
            referenced: "CouplingExt.Auditor",
            from: "CouplingCore.Ledger",
            mask: "edge sameTarget foreignTarget typeMention member siteForeignPlain",
            first: "Sources/CouplingExt/Ledger+Audit.swift:7:28"
        ),
        // Containers with no owner: no placement bits beside the target.
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "record:CouplingCore::func makeLedger() -> Ledger",
            mask: "sameTarget typeMention sitePlain member",
            first: core + "Ledger.swift:13:29"
        ),
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "record:coupling-tool::<top-level code> @ Sources/coupling-tool/main.swift",
            mask: "otherTarget implicit member",
            first: "Sources/coupling-tool/main.swift:10:14"
        ),
        // Erratum E5's edge: the local types' stored properties, counted
        // from the enclosing functions (`localTypePlacement` in the
        // cross-check, step 11).
        Expected(
            referenced: "CouplingCore.Ledger",
            from: "CouplingCore.Locals",
            mask: "edge sameTarget ownerTarget implicit typeMention sitePlain member",
            first: core + "Locals.swift:7:25"
        ),
        // Erratum E10: a result builder on a property, whose `buildBlock`
        // the body calls implicitly; a global actor on a function; a
        // property wrapper on a local variable and on a stored property,
        // each with its implicit initialiser and its `wrappedValue`.
        Expected(
            referenced: "CouplingCore.LineBuilder",
            from: "CouplingCore.Receipt",
            mask: "edge sameTarget ownerTarget implicit typeMention siteAttributeName",
            first: core + "Edges.swift:113:6"
        ),
        Expected(
            referenced: "CouplingCore.DeskActor",
            from: "CouplingCore.Teller",
            mask: "edge sameTarget ownerTarget typeMention siteAttributeName",
            first: core + "Edges.swift:128:6"
        ),
        Expected(
            referenced: "CouplingCore.Clamped",
            from: "CouplingCore.Dial",
            mask: "edge sameTarget ownerTarget implicit typeMention member siteAttributeName",
            first: core + "Edges.swift:149:10"
        ),
        Expected(
            referenced: "CouplingCore.Clamped",
            from: "CouplingCore.Gauge",
            mask: "edge sameTarget ownerTarget implicit typeMention member siteAttributeName",
            first: core + "Edges.swift:142:6"
        )
    ]

    /// A row's referenced type and referrer, as `Expected` names them.
    private static func label(_ row: TypeEdges.Row) -> String {
        let from = switch row.from {
        case .owner(_, let identity):
            identity.module + "." + identity.typePath

        case .container(let description):
            description
        }
        return row.toType.module + "." + row.toType.typePath + " <- " + from
    }

    @Test("""
        each bit on its hand-picked pair of the Coupling fixture: qualifiers in types and on BOM line 1, not \
        A.f() or A.case; default arguments, extension heads and attributes' names; implicit, enum case and \
        member references; owner, foreign and other targets; containers with no owner
        """)
    func bits() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        let rows = Dictionary(harness.coupling.typeEdges.rows.map { (Self.label($0), $0) }) { first, _ in first }
        for want in Self.expected {
            let row = try #require(rows[want.referenced + " <- " + want.from], "no row \(want.from)")
            #expect(row.mask.names.joined(separator: " ") == want.mask, "\(want.from)")
            #expect("\(row.file):\(row.line):\(row.column)" == want.first, "\(want.from)")
        }
        #expect(harness.coupling.typeEdges.rows.count == 68)
    }

    @Test("""
        on the Index fixture, Ledger and Ledger.Index name each other as nested types: both rows carry \
        nested and never edge, and their pairs are no M7 edge
        """)
    func nested() throws {
        let harness = try CouplingHarness()
        defer { harness.remove() }
        let rows = Dictionary(harness.coupling.typeEdges.rows.map { (Self.label($0), $0) }) { first, _ in first }
        let inward = try #require(rows["IndexCore.Ledger <- IndexCore.Ledger.Index"])
        let outward = try #require(rows["IndexCore.Ledger.Index <- IndexCore.Ledger"])
        #expect(inward.mask.names == [
            "sameTarget", "ownerTarget", "nested", "implicit", "typeMention", "sitePlain", "member"
        ])
        #expect(outward.mask.names == ["sameTarget", "ownerTarget", "nested", "typeMention", "sitePlain", "member"])
        #expect(harness.graph.typeEdges["s:9IndexCore6LedgerV"]?.contains("s:9IndexCore6LedgerV0A0V") != true)
        #expect(harness.coupling.typeEdges.rows.count == 22)
        #expect(harness.coupling.typeEdges.rows.contains { $0.mask.contains(.siteQualifier) } == false)
    }

    @Test("every type mention of both fixtures finds its token in SwiftStats' parse", arguments: [
        RecordedFixture.coupling, .index
    ])
    func everySiteFound(_ fixture: RecordedFixture) throws {
        let harness = try CouplingHarness(fixture)
        defer { harness.remove() }
        #expect(harness.coupling.typeEdges.siteNotFound == 0)
        #expect(harness.graph.siteNotFound == 0)
    }

    @Test("""
        without the parsed files no mention finds its token: each type mention counts once and is classed \
        plain, so no row keeps another site bit
        """)
    func sitesNeedTheParse() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        var input = harness.input
        input.parsed = [:]
        let graph = ReferenceGraph(input)
        let edges = TypeEdges(
            graph: graph,
            ownership: input.ownership,
            snapshot: harness.snapshot,
            scanned: harness.joinable
        )
        let mentions = input.facts.references.count { located in
            let occurrence = located.occurrence
            guard occurrence.roles & IndexSymbolKind.Role.implicit == 0,
                  let type = input.ownership.types[occurrence.usr], type.isProduction else {
                return false
            }
            let container = harness.resolver.container(of: located)
            let isTest = container.target.map(input.testModules.contains) ?? false
            return isTest == false && container.owner != occurrence.usr
        }
        #expect(mentions > 0 && graph.siteNotFound == mentions)
        let others: TypeEdgeMask = [.siteQualifier, .siteSignature, .siteExtensionHead, .siteAttributeName]
        #expect(edges.rows.allSatisfy { $0.mask.isDisjoint(with: others) })
        #expect(edges.rows.map(\.from) == harness.coupling.typeEdges.rows.map(\.from))
    }

    @Test("the system modules each target's files import, CouplingCore's Foundation and Darwin among them")
    func systemModules() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        let pairs = harness.coupling.typeEdges.systemModules.map { $0.module + " " + $0.systemModule }
        #expect(pairs == [
            "CouplingCore Darwin", "CouplingCore Foundation", "CouplingCore Swift",
            "CouplingCore _SwiftConcurrencyShims",
            "CouplingCoreTests Swift", "CouplingCoreTests Testing", "CouplingCoreTests _SwiftConcurrencyShims",
            "CouplingExt Swift", "CouplingExt _SwiftConcurrencyShims",
            "CouplingUI Swift", "CouplingUI SwiftUI", "CouplingUI _SwiftConcurrencyShims",
            "coupling-base Swift", "coupling-base _SwiftConcurrencyShims",
            "coupling-tool Swift", "coupling-tool _SwiftConcurrencyShims"
        ])
    }
}
