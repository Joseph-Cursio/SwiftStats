//
//  CrossCheckTests.swift
//  SwiftStatsCoreTests
//
//  The cross-check of the syntax side against the index side (M7b, design
//  §6, §9.1, §9.2 step 7): the Coupling fixture's kinds and the "not
//  compared" reasons. The per-kind rules are `CrossCheckTests+Rules` and
//  `+Precedence`, the derivations `+Derivations`, the JSON `+JSON` and a
//  fresh report against a stored and a carried one `+Stored`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The cross-check (M7b design §6, §9.2): on the Coupling fixture's T1
/// scan the kinds are §9.1's table, every row's family and side reached,
/// with the exact tallies the independent checker agrees with
/// (`coupling-check.py crosscheck`, steps 7 and 11); the two items erratum
/// E5 named, the index-only edge `Locals → Ledger` and its referrer, are
/// `localTypePlacement` (step 11), as are the two local `Collector`s' own, and
/// no item is unclassified. Each production type's syntax referrers number its
/// `caWithinModule` wherever no key involved is shared (§6.2.4 as amended).
/// Each "not compared" reason applies in §6.5's order, the block then holding
/// only it.
@Suite("Cross-check")
struct CrossCheckTests {
    /// §9.1's kinds table: each row's kind, then its family and side as
    /// "<family> <side>", `-` for a module value's side.
    static let fixtureRows: [(kind: CrossCheckKind, place: String)] = [
        (.buildConfiguration, "edges syntax"), (.buildConfiguration, "referrers syntax"),
        (.buildConfiguration, "modulePairs syntax"),
        (.pluginTarget, "edges syntax"), (.pluginTarget, "modulePairs syntax"),
        (.identityShared, "edges index"), (.identityShared, "referrers index"),
        (.crossModuleCycle, "cycles index"),
        (.crossModule, "edges index"), (.crossModule, "referrers index"),
        (.systemModule, "modulePairs syntax"), (.systemModule, "moduleValues -"),
        (.reexport, "modulePairs index"), (.reexport, "moduleValues -"),
        (.testScope, "testModules syntax"),
        (.extensionPlacement, "edges syntax"), (.extensionPlacement, "referrers syntax"),
        (.extensionPlacement, "edges index"),
        (.nestingFamily, "edges index"),
        (.localTypePlacement, "edges index"), (.localTypePlacement, "referrers index"),
        (.localTypePlacement, "edges syntax"), (.localTypePlacement, "referrers syntax"),
        (.qualifierReference, "edges index"),
        (.signatureExpression, "edges index"),
        (.attributeName, "edges index"), (.attributeName, "referrers index"),
        (.ownerlessReferrer, "referrers index"),
        (.inferredReceiver, "edges index"),
        (.implicitMemberCase, "edges index"),
        (.typealiasExpansion, "edges syntax"),
        (.implicitOnly, "edges index")
    ]

    /// The fixture's tallies per kind, family and side, as `countsBySide`
    /// lists them; the checker computes the same from the store.
    static let fixtureTallies = """
        buildConfiguration modulePairs syntax 1, buildConfiguration moduleValues - 1, \
        buildConfiguration edges syntax 1, buildConfiguration referrers syntax 1, \
        pluginTarget modulePairs syntax 1, pluginTarget moduleValues - 1, pluginTarget edges syntax 3, \
        pluginTarget referrers syntax 3, identityShared edges index 1, \
        identityShared referrers index 1, crossModuleCycle cycles index 1, \
        crossModule edges index 3, crossModule referrers index 1, systemModule modulePairs syntax 4, \
        systemModule moduleValues - 2, reexport modulePairs index 1, reexport moduleValues - 2, \
        testScope testModules syntax 1, extensionPlacement edges index 1, extensionPlacement edges syntax 3, \
        extensionPlacement referrers syntax 3, nestingFamily edges index 4, nestingFamily referrers index 4, \
        nestingFamily cycles index 1, localTypePlacement edges index 1, localTypePlacement edges syntax 2, \
        localTypePlacement referrers index 1, localTypePlacement referrers syntax 2, \
        qualifierReference edges index 4, qualifierReference referrers index 4, \
        signatureExpression edges index 2, signatureExpression referrers index 2, \
        attributeName edges index 3, attributeName referrers index 3, \
        ownerlessReferrer referrers index 6, inferredReceiver edges index 1, inferredReceiver referrers index 1, \
        implicitMemberCase edges index 1, implicitMemberCase referrers index 1, \
        typealiasExpansion edges syntax 1, typealiasExpansion referrers syntax 1, \
        implicitOnly edges index 1, implicitOnly referrers index 1
        """

    /// The two items erratum E5 named and step 11's rule 13 classes: the
    /// index-only edge `Locals → Ledger`, whose mentions are the local
    /// `Collector`s' stored properties (`Locals.swift:7:25`, `:15:27`), and
    /// the referrer it implies; and the same of each `Collector` on the syntax
    /// side, since both sides name the function it is local to.
    static let localPlacements = [
        ("edges", "index", "Locals", "Ledger"),
        ("edges", "syntax", "Collector", "Ledger"),
        ("edges", "syntax", "Collector", "Ledger"),
        ("referrers", "index", "Ledger", "Locals"),
        ("referrers", "syntax", "Ledger", "Collector"),
        ("referrers", "syntax", "Ledger", "Collector")
    ].map { family, side, first, second in
        CrossCheckListing(
            family: family,
            side: side,
            kind: "localTypePlacement",
            key: ["CouplingCore", first, "", "nominal", "CouplingCore", second, "", "nominal"]
        )
    }

    /// How many of the fixture's production nominal types the referrer
    /// count check compares: those whose key and whose sources' keys no
    /// other syntax type or USR shares.
    static let referrerTypesCompared = 84

    /// Index runs that didn't run, each with the text its block reads.
    static let unrun: [(run: CollectorStatus, text: String)] = [
        (
            CollectorStatus(
                name: IndexAdapter.name,
                state: .skipped,
                version: nil,
                reason: "not requested; scan --index runs it",
                options: []
            ),
            "needs index: skipped, not requested; scan --index runs it"
        ),
        (
            CollectorStatus(
                name: IndexAdapter.name,
                state: .failed,
                version: nil,
                reason: "the build failed",
                options: []
            ),
            "needs index: failed, the build failed"
        ),
        (
            CollectorStatus(name: IndexAdapter.name, state: .failed, version: nil, reason: nil, options: []),
            "needs index: failed"
        )
    ]

    /// `report`'s `countsBySide` on one line: kind, family, side (`-` for
    /// none) and count, comma-separated.
    static func tallies(_ report: CrossCheckReport) -> String {
        report.countsBySide.map { count in
            "\(count.kind.rawValue) \(count.family?.rawValue ?? "?") \(count.side?.rawValue ?? "-") \(count.count)"
        }
        .joined(separator: ", ")
    }

    /// The cross-check of the Coupling fixture's T1 scan.
    static func fixtureBlock() async throws -> CrossCheckReport {
        var block: CrossCheckReport?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            block = outcome.report.syntaxCoupling?.crossCheck
        }
        return try #require(block)
    }

    @Test("the Coupling fixture's T1 cross-check holds §9.1's kinds, each row's family and side, the checker's tallies")
    func fixtureKinds() async throws {
        let block = try await Self.fixtureBlock()
        let kinds = Set(block.items.map(\.kind))
        let reached = Set(block.items.map { "\($0.kind.rawValue) \($0.family.rawValue) \($0.side?.rawValue ?? "-")" })

        #expect(block.notCompared == nil)
        #expect(kinds == Set(Self.fixtureRows.map(\.kind)))
        for row in Self.fixtureRows {
            #expect(reached.contains("\(row.kind.rawValue) \(row.place)"))
        }
        #expect(Self.tallies(block) == Self.fixtureTallies)
        #expect(block.items.count == 83)
        #expect(block.agreements.map(\.count) == [5, 29, 38, 38, 3])
        #expect(block.excluded == CrossCheckReport.Excluded(selfPairs: 0, implicitModulePairs: 0))
        let placed = block.items.filter { $0.kind == .localTypePlacement }
        #expect(placed.map(CrossCheckListing.init) == Self.localPlacements)
        #expect(block.items.contains { $0.kind == .unclassified } == false)
    }

    @Test("the Coupling fixture's T1 cross-check leaves no item unclassified, its counts ending in unclassified 0")
    func fixtureClassified() async throws {
        let block = try await Self.fixtureBlock()

        #expect(block.items.contains { $0.kind == .unclassified } == false)
        #expect(block.counts.last == CrossCheckCount(kind: .unclassified, family: nil, side: nil, count: 0))
        #expect(block.counts.first { $0.kind == .localTypePlacement }?.count == 6)
    }

    @Test("""
        each production type's syntax referrers, by key, number its caWithinModule wherever neither its key nor a \
        source's is shared (§6.2.4)
        """)
    func referrersCountCaWithinModule() async throws {
        var scanned: ScanReport?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            scanned = outcome.report
        }
        let report = try #require(scanned)
        let types = try #require(report.syntaxCoupling?.types)
        let facts = CrossCheckFacts(report: report)
        var run = CrossCheck(facts: facts)
        run.compareEdges()
        var sources: [CrossCheckKey: Set<CrossCheckKey>] = [:]
        for key in run.syntaxEdges.keys {
            sources[key.target, default: []].insert(key.source)
        }
        var compared = 0
        for type in types where type.isTest == false && type.kindClass == .nominal {
            let key = facts.key(of: type.identity)
            let referrers = sources[key] ?? []
            if run.isShared(key) || referrers.contains(where: run.isShared) {
                continue
            }
            compared += 1
            #expect(referrers.count == type.caWithinModule, "\(type.module).\(type.typePath)")
        }

        #expect(compared == Self.referrerTypesCompared)
    }

    @Test("the Coupling fixture's T0 cross-check is not compared, in the signals' needsIndex words")
    func fixtureSyntaxOnly() async throws {
        var block: CrossCheckReport?
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            block = outcome.report.syntaxCoupling?.crossCheck
        }
        let expected = CrossCheckNotCompared(
            reason: .needsIndex,
            text: "needs index: skipped, not requested; scan --index runs it"
        )

        #expect(try #require(block) == .notCompared(expected))
    }

    @Test("a scan from before M7's schema is not compared, whatever its index run")
    func predatesM7() {
        var facts = CrossCheckSamples.facts()
        facts.schemaVersion = SignalRequirement.firstM7Schema - 1
        facts.indexRun = nil
        let early = CrossCheck.make(facts)
        facts.schemaVersion = SignalRequirement.firstM7Schema

        #expect(early.notCompared == CrossCheckNotCompared(
            reason: .predatesM7,
            text: "the scan predates M7's index results"
        ))
        #expect(CrossCheck.make(facts).notCompared == .indexAbsent)
    }

    @Test("an index run that didn't run is not compared, in the signals' needsIndex words", arguments: unrun)
    func needsIndex(run: CollectorStatus, text: String) {
        var facts = CrossCheckSamples.facts()
        facts.indexRun = run

        #expect(CrossCheck.make(facts) == .notCompared(CrossCheckNotCompared(reason: .needsIndex, text: text)))
    }

    @Test("a report with no index run reads needs index: absent")
    func indexAbsent() {
        var facts = CrossCheckSamples.facts()
        facts.indexRun = nil

        let expected = CrossCheckNotCompared(reason: .needsIndex, text: "needs index: absent")

        #expect(CrossCheck.make(facts).notCompared == expected)
    }

    @Test("an index run with no production type and no module edge is not compared, before its rule is read")
    func noIndexRows() {
        var facts = CrossCheckSamples.facts()
        facts.indexTypes = []
        facts.indexRun = CollectorStatus(name: IndexAdapter.name, state: .ran, version: nil, reason: nil, options: [])
        let expected = CrossCheckNotCompared(
            reason: .noIndexRows,
            text: "the index holds no production type and no module edge"
        )

        #expect(CrossCheck.make(facts).notCompared == expected)
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 1, files: 1)
        ]
        #expect(CrossCheck.make(facts).notCompared?.reason == .indexPredatesM7b)
    }

    @Test("an index run without an edges: rule is not compared; with one, the sides are")
    func indexPredatesM7b() {
        var facts = CrossCheckSamples.facts()
        facts.addBoth(CrossCheckSamples.nominal("Core", "Ledger"))
        facts.indexRun = CollectorStatus(
            name: IndexAdapter.name,
            state: .ran,
            version: nil,
            reason: nil,
            options: ["types: v1"]
        )
        let expected = CrossCheckNotCompared(
            reason: .indexPredatesM7b,
            text: "the index results predate M7b (no `edges:` rule)"
        )

        #expect(CrossCheck.make(facts) == .notCompared(expected))
        facts.indexRun = CrossCheckSamples.ranIndex
        let compared = CrossCheck.make(facts)
        #expect(compared.notCompared == nil)
        #expect(compared.excluded != nil)
        #expect(compared.agreements.map(\.family) == CrossCheckFamily.agreeing)
    }

    @Test("a block not compared holds no agreement, exclusion, count or item")
    func notComparedIsEmpty() {
        let block = CrossCheckReport.notCompared(.indexAbsent)

        #expect(block.agreements.isEmpty && block.excluded == nil && block.items.isEmpty)
        #expect(block.counts.isEmpty && block.countsBySide.isEmpty)
    }
}
