@testable import SwiftStatsCore
import Testing

/// The type-edge rows against M7's counts on both recorded fixtures (M7b,
/// design §5.1, §5.2, §5.4): the rows are exactly the fan-in referrers,
/// re-derive each `typeIndex` row's counts and cycle, and keep the mask's
/// and the order's rules.
extension TypeEdgeMaskTests {
    /// The two local `Collector` types' USRs.
    private static let collectors = [
        "s:12CouplingCore6LocalsV5firstSiyF9CollectorL_V", "s:12CouplingCore6LocalsV6secondSiyF9CollectorL_V"
    ]

    /// The referrer `row` names, as M7's fan-in sets hold it.
    private static func referrer(_ row: TypeEdges.Row) -> String {
        switch row.from {
        case .owner(let usr, _):
            "owner:" + usr

        case .container(let description):
            description
        }
    }

    @Test("""
        per USR, the rows with sameTarget and otherTarget count typeIndex's same- and other-module referrers, \
        and M7's cycles over the edge rows give its cycle numbers, the two Collector USRs included
        """, arguments: [RecordedFixture.coupling, .index])
    func countsFollowRows(_ fixture: RecordedFixture) throws {
        let harness = try CouplingHarness(fixture)
        defer { harness.remove() }
        let rows = harness.coupling.typeEdges.rows
        var edges: [SpelledName: Set<SpelledName>] = [:]
        for row in rows where row.mask.contains(.edge) {
            if case .owner(let usr, _) = row.from {
                edges[SpelledName(usr), default: []].insert(SpelledName(row.toUsr))
            }
        }
        let ownership = harness.input.ownership
        let production = ownership.types.values.filter(\.isProduction)
        let cycles = TypeCycles(nodes: production.map(\.usr), edges: edges) { usr in
            ownership.types[usr]?.identity ?? .unknown
        }
        for type in harness.coupling.types {
            let held = rows.filter { $0.toUsr == type.usr }
            #expect(held.count { $0.mask.contains(.sameTarget) } == type.referrersSameModule, "\(type.usr)")
            #expect(held.count { $0.mask.contains(.otherTarget) } == type.referrersOtherModules, "\(type.usr)")
            #expect(cycles.numbers[SpelledName(type.usr)] == type.cycle, "\(type.usr)")
        }
        #expect(edges == harness.graph.typeEdges)
        if fixture == .coupling {
            for usr in Self.collectors {
                let row = try #require(harness.coupling.types.first { $0.usr == usr })
                #expect(row.referrersSameModule == 1 && row.referrersOtherModules == 0 && row.cycle == nil)
                #expect(rows.filter { $0.toUsr == usr }.map(Self.referrer) == ["owner:s:12CouplingCore6LocalsV"])
            }
            #expect(harness.coupling.types.count { $0.cycle != nil } == 11)
        }
    }

    @Test("""
        the rows are exactly the members of M7's same- and other-module referrer sets, one per referrer and \
        USR, with the identities of their types
        """, arguments: [RecordedFixture.coupling, .index])
    func rowsAreTheReferrers(_ fixture: RecordedFixture) throws {
        let harness = try CouplingHarness(fixture)
        defer { harness.remove() }
        let ownership = harness.input.ownership
        var expected: Set<[String]> = []
        for (usr, referrers) in harness.graph.typeReferrers {
            for referrer in referrers.sameModule.union(referrers.otherModules) {
                switch referrer {
                case .owner(let owner):
                    expected.insert([usr.text, "owner:" + owner.text])

                case .container(let identity):
                    expected.insert([usr.text, identity.description])
                }
            }
        }
        let rows = harness.coupling.typeEdges.rows
        #expect(Set(rows.map { [$0.toUsr, Self.referrer($0)] }) == expected)
        #expect(rows.count == expected.count)
        for row in rows {
            #expect(ownership.types[SpelledName(row.toUsr)]?.identity == row.toType)
            #expect(ownership.types[SpelledName(row.toUsr)]?.isProduction == true)
            if case let .owner(usr, identity) = row.from {
                #expect(ownership.types[SpelledName(usr)]?.identity == identity)
            }
        }
    }

    @Test("""
        each mask keeps §5.2's rules: no reserved bit; one or both target bits; owner rows one or both placement \
        bits, container rows none and never edge or nested; nested never edge; site bits exactly with typeMention, the \
        foreign plain one only in rows with a foreign reference and the plain one only beside a reference at home
        """, arguments: [RecordedFixture.coupling, .index])
    func masksKeepTheRules(_ fixture: RecordedFixture) throws {
        let harness = try CouplingHarness(fixture)
        defer { harness.remove() }
        for row in harness.coupling.typeEdges.rows {
            let mask = row.mask
            #expect(mask.hasReservedBits == false)
            #expect(mask.isDisjoint(with: [.sameTarget, .otherTarget]) == false)
            switch row.from {
            case .owner:
                #expect(mask.isDisjoint(with: [.ownerTarget, .foreignTarget]) == false)

            case .container:
                #expect(mask.isDisjoint(with: [.ownerTarget, .foreignTarget, .edge, .nested]))
            }
            #expect(mask.isSuperset(of: [.nested, .edge]) == false)
            #expect(mask.contains(.typeMention) == (mask.isDisjoint(with: TypeEdgeMask.sites) == false))
            #expect(mask.isDisjoint(with: [.implicit, .typeMention, .memberCase, .member]) == false)
            #expect(mask.contains(.siteForeignPlain) == false || mask.contains(.foreignTarget))
            #expect(mask.contains(.sitePlain) == false || mask.contains(.foreignTarget) == false
                || mask.contains(.ownerTarget))
        }
    }

    @Test("""
        the rows are in code point order of their parts, an owner before a container of the same type, \
        and each order key is distinct
        """, arguments: [RecordedFixture.coupling, .index])
    func rowOrder(_ fixture: RecordedFixture) throws {
        let harness = try CouplingHarness(fixture)
        defer { harness.remove() }
        let keys = harness.coupling.typeEdges.rows.map(\.orderKey)
        #expect(zip(keys, keys.dropFirst()).allSatisfy { CodePointOrder.precedes($0, $1) })
        let ledger = harness.coupling.typeEdges.rows.filter { $0.toType.typePath == "Ledger" }.map(\.orderKey)
        #expect(ledger.first?[4] == "0" && ledger.last?[4] == "1")
    }

    @Test("an order key spells an owner's parts with an empty container, and a container's the other way round")
    func orderKeys() {
        let target = TypeIdentity(module: "M", typePath: "T", typeFile: "")
        let owner = TypeEdges.Row(
            toUsr: "s:T",
            toType: target,
            from: .owner(usr: "s:O", identity: TypeIdentity(module: "N", typePath: "O", typeFile: "o.swift")),
            mask: .edge,
            file: "o.swift",
            line: 1,
            column: 2
        )
        let container = TypeEdges.Row(
            toUsr: "s:T",
            toType: target,
            from: .container("file:f.swift"),
            mask: .sameTarget,
            file: "f.swift",
            line: 3,
            column: 4
        )
        #expect(owner.orderKey == ["M", "T", "", "s:T", "0", "N", "O", "o.swift", "s:O", ""])
        #expect(container.orderKey == ["M", "T", "", "s:T", "1", "", "", "", "", "file:f.swift"])
    }

    @Test("a container referrer is named record:, symbol:, type: with its three parts, or file:")
    func containerDescriptions() {
        let identities: [ReferenceContainer.Identity] = [
            .record("M::func f()"),
            .symbol("s:1M1xSivp"),
            .type(TypeIdentity(module: "M", typePath: "Array", typeFile: "")),
            .type(TypeIdentity(module: "M", typePath: "Hidden", typeFile: "Sources/M/A.swift")),
            .file("Sources/M/B.swift")
        ]
        #expect(identities.map(\.description) == [
            "record:M::func f()", "symbol:s:1M1xSivp", "type:M|Array|", "type:M|Hidden|Sources/M/A.swift",
            "file:Sources/M/B.swift"
        ])
    }
}
