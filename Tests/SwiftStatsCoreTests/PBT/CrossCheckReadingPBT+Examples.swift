//
//  CrossCheckReadingPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Reports read by name (M7b, design §5.4, §6.1), through the property's own
//  check: the Coupling fixture's, ones of earlier schemas, one with a plugin
//  target, one whose function records are nested in each other, one with local
//  types of one name, and one no scan gives, whose index holds the two lists
//  of an `edges:` rule its run didn't have. And the planted defects' output
//  the check must detect.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckReadingPBT {
    /// Two functions in no type, nested in each other.
    private static let looped = (first: "Core.first()", second: "Core.second()")
    /// The file-scoped type two rows name, its name in decomposed form.
    private static let hidden = CrossCheckSamples.fileScoped("Core", "Cafe\u{301}", file: "Menu.swift")
    /// The local type in the first function.
    private static let bolt = CrossCheckSamples.local("Core", "Bolt", in: looped.first)
    /// Its USR, and those of the two functions, the first of which begins it.
    private static let boltUSR = "s:first4BoltL_V"
    private static let loopedUSRs = [
        IndexRecordUSR.naming(looped.first, usr: "s:first", accessor: nil),
        IndexRecordUSR.naming(looped.second, usr: "s:second", accessor: nil)
    ]
    /// The one local type of `loopedFacts()` compared by its function.
    private static let loopedLocals = [SpelledName(boltUSR): bolt]

    /// How many references `bolt` has to `hidden`.
    private static let boltReferences = 2

    /// `bolt`'s edge to `hidden`, with `conditionalReferences` of its
    /// references inside an `#if`.
    private static func localEdge(conditionalReferences: Int?) -> CrossCheckFacts.SyntaxEdge {
        CrossCheckFacts.SyntaxEdge(
            source: bolt,
            target: hidden,
            kinds: ["body"],
            targetClass: nil,
            aliasOnly: false,
            references: boltReferences,
            conditionalReferences: conditionalReferences,
            file: nil,
            line: nil
        )
    }

    /// The row of a plain mention of `bolt` by `owner`, which names it with
    /// the function `localTo`.
    private static func boltRow(from owner: SyntaxTypeIdentity, localTo: String) -> CrossCheckFacts.TypeEdge {
        let row = CrossCheckSamples.row(owner, bolt, mask: CrossCheckSamples.plainMention)
        var target = row.target
        target.localTo = localTo
        return CrossCheckFacts.TypeEdge(
            target: target,
            source: row.source,
            container: nil,
            mask: row.mask,
            file: row.file,
            line: row.line,
            column: row.column
        )
    }

    /// `CrossCheckSamples`' facts with `hidden`, which an owner's row and a
    /// container's name, `bolt`, which an owner's names, and its edge, whose
    /// references inside an `#if` weren't counted, a system module, and the
    /// two functions, in no type, nested in each other.
    private static func loopedFacts() -> CrossCheckFacts {
        let anchor = CrossCheckSamples.nominal("Core", "Anchor")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(hidden)
        facts.addSyntax(bolt)
        facts.indexTypes.append(CrossCheckSamples.indexType(bolt, usr: boltUSR, cycle: nil))
        facts.tellApart(loopedLocals)
        facts.syntaxEdges = [localEdge(conditionalReferences: nil)]
        facts.typeEdges = [
            CrossCheckSamples.row(anchor, hidden, mask: CrossCheckSamples.plainMention),
            CrossCheckSamples.containerRow("symbol:s:main", hidden, mask: [.sameTarget, .member]),
            boltRow(from: anchor, localTo: looped.first)
        ]
        facts.systemModules = [IndexSystemModule(module: "Core", systemModule: "Foundation")]
        facts.functionTypes = [
            looped.first: CrossCheckFacts.FunctionType(
                module: "Core",
                typePath: nil,
                typeFile: nil,
                parentKey: looped.second
            ),
            looped.second: CrossCheckFacts.FunctionType(
                module: "Core",
                typePath: nil,
                typeFile: nil,
                parentKey: looped.first
            )
        ]
        return facts
    }

    /// `facts` with an index run whose options hold no `edges:` rule.
    private static func ruleless(_ facts: CrossCheckFacts) -> CrossCheckFacts {
        var changed = facts
        changed.indexRun = CollectorStatus(
            name: "index",
            state: .ran,
            version: nil,
            reason: nil,
            options: ["units: v1"]
        )
        return changed
    }

    @Test("the Coupling fixture's facts are read back from a report holding them, and give its own cross-check")
    func fixtureReportRead() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let facts = CrossCheckFacts(report: outcome.report)
            let usrs = outcome.report.index?.records ?? []
            let read = CrossCheckFacts(report: try ReportWriter.report(of: facts, usrs: usrs))
            let block = CrossCheck.make(read)
            let locals = facts.localTypes.byUSR

            #expect(Self.checkReading(read, block, facts, locals: locals, hasRule: true))
            #expect(block == outcome.report.syntaxCoupling?.crossCheck)
            #expect(facts.functionTypes.count > 1 && facts.typeEdges.count > 1)
            #expect(locals.values.count { $0.typePath == "Collector" } == 2)
            #expect(facts.typeEdges.contains { $0.target.localTo.isEmpty == false })
        }
    }

    @Test("a report of an earlier schema is read with it, and one from before M7 isn't compared")
    func earlierSchemaRead() throws {
        for schema in Set(CrossCheckFactsGen.schemas) {
            var facts = CrossCheckSamples.facts()
            facts.schemaVersion = schema
            let read = CrossCheckFacts(report: try ReportWriter.report(of: facts, usrs: []))
            let block = CrossCheck.make(read)

            #expect(Self.checkReading(read, block, facts, locals: [:], hasRule: true))
            #expect((block.notCompared?.reason == .predatesM7) == (schema < CrossCheckFactsGen.firstWithIndex))
        }
    }

    @Test("a plugin target is read as one, and a test target and two libraries aren't")
    func pluginTargetRead() throws {
        let facts = CrossCheckSamples.facts()
        let read = CrossCheckFacts(report: try ReportWriter.report(of: facts, usrs: []))

        #expect(Self.checkReading(read, CrossCheck.make(read), facts, locals: [:], hasRule: true))
        #expect(read.targets.filter(\.isPlugin).map(\.name) == ["Plug"])
        #expect(read.targets.filter(\.isTest).map(\.name) == ["CoreTests"])
    }

    @Test("two function records nested in each other are read so, and the cross-check of a local type there ends")
    func parentKeyLoopRead() throws {
        let facts = Self.loopedFacts()
        let read = CrossCheckFacts(report: try ReportWriter.report(of: facts, usrs: Self.loopedUSRs))

        #expect(Self.checkReading(read, CrossCheck.make(read), facts, locals: Self.loopedLocals, hasRule: true))
        #expect(read.functionTypes[Self.looped.first]?.parentKey == Self.looped.second)
        #expect(read.functionTypes[Self.looped.second]?.parentKey == Self.looped.first)
    }

    /// Pins what is read today from a report no scan gives: the two lists
    /// beside a run without an `edges:` rule, which design §5.4 leaves out.
    /// They are read, though the reader's own header says only the rule's
    /// are; nothing shows it, since the two sides are then not compared.
    /// Whether the reader should go by the options is the owner's to rule.
    @Test("type edges and system modules beside a run with no `edges:` rule aren't read, and nothing is compared")
    func edgesWithoutTheOptionAreIgnored() throws {
        let ruled = Self.loopedFacts()
        let facts = Self.ruleless(ruled)
        var report = try ReportWriter.report(of: facts, usrs: Self.loopedUSRs)
        #expect(report.index != nil && report.index?.edgeLists == nil)
        report.index = ReportWriter.index(of: ruled, records: report.records, usrs: Self.loopedUSRs)
        #expect(report.index?.edgeLists?.typeEdges.count == 3)
        let read = CrossCheckFacts(report: report)
        let block = CrossCheck.make(read)
        var expected = facts
        expected.typeEdges = []
        expected.systemModules = []

        #expect(block.notCompared?.reason == .indexPredatesM7b && block.items.isEmpty)
        withKnownIssue("the index's two lists are read whatever the run's options") {
            #expect(Self.checkReading(read, block, expected, locals: Self.loopedLocals, hasRule: false))
        }
    }

    @Test("planted defects' output fails the reading check, each a fact read from another place or not at all")
    func readingDefectsDetected() throws {
        var facts = Self.loopedFacts()
        facts.schemaVersion = CrossCheckFactsGen.firstWithIndex
        let read = CrossCheckFacts(report: try ReportWriter.report(of: facts, usrs: Self.loopedUSRs))
        let locals = Self.loopedLocals
        let anchor = CrossCheckSamples.nominal("Core", "Anchor")
        let elsewhere = CrossCheckSamples.local("Core", "Bolt", in: Self.looped.second)
        let planted: [(defect: String, change: (inout CrossCheckFacts) -> Void)] = [
            ("the schema taken to be this build's", { $0.schemaVersion = ScanReport.currentSchemaVersion }),
            ("module values read from the project's roll-ups", { $0.moduleValues = [:] }),
            ("the first collector's run read as the index's", { facts in
                facts.indexRun = CollectorStatus(
                    name: "build",
                    state: .skipped,
                    version: nil,
                    reason: "not requested",
                    options: []
                )
            }),
            ("a count that is null read as 0", { facts in
                facts.syntaxEdges = [Self.localEdge(conditionalReferences: 0)]
            }),
            ("a `parentKey` left out where the chain loops", { $0.functionTypes[Self.looped.second]?.parentKey = nil }),
            ("container rows dropped", { $0.typeEdges.removeAll { $0.source == nil } }),
            ("no local type's function read", { $0.tellApart([:]) }),
            ("a local type read as another function's", { facts in
                facts.tellApart([SpelledName(Self.boltUSR): elsewhere])
            }),
            ("a local type told apart and the row naming it not", { facts in
                facts.typeEdges = facts.typeEdges.dropLast() + [Self.boltRow(from: anchor, localTo: "")]
            }),
            ("names read in composed form", { facts in
                facts.indexTypes = facts.indexTypes.map { row in
                    let path = NFC.normalized(row.typePath)
                    let type = CrossCheckSamples.fileScoped(row.module, path, file: row.typeFile ?? "")
                    return CrossCheckSamples.indexType(type, usr: row.usr, cycle: row.cycle)
                }
            })
        ]

        #expect(Self.checkReading(read, CrossCheck.make(read), facts, locals: locals, hasRule: true))
        for (defect, change) in planted {
            var changed = read
            change(&changed)
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkReading(changed, CrossCheck.make(read), facts, locals: locals, hasRule: true)
            }
        }
    }
}
