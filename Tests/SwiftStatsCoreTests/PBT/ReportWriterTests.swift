//
//  ReportWriterTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `ReportWriter` (M7b PBT round 2, design §4.1: a
//  reference agrees with the fixture or a hand-worked input before it
//  judges the product). The Coupling fixture's facts, written, give each
//  part of the fixture's own T1 report the cross-check reads, as the scan
//  left it, each record's USRs and each row's of a local type told apart by
//  its function (§3.5) among them; and hand-built facts give the parts
//  written out below. A part
//  is read here from the report's own types, never through the product's
//  reading of a report.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The report writer agrees with a scan's report and a hand-worked one
/// (design D12: a reference has examples of its own).
@Suite("Cross-check report writer")
struct ReportWriterTests {
    /// The hand-built facts' functions: one in a type, one nested in it.
    private static let functionTypes = [
        "Core.make()": CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: "Outer.Hidden",
            typeFile: "Outer.swift"
        ),
        "Core.make() / inner()": CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: nil,
            typeFile: nil,
            parentKey: "Core.make()"
        )
    ]

    /// The parts of `report` that hold the cross-check's inputs (design
    /// §6.1), by name, each entry on a line.
    static func parts(of report: ScanReport) -> [String: [String]] {
        let index = report.index
        let syntax = report.syntaxCoupling
        return [
            "run": report.collectors.filter { $0.name == "index" }.map { "\($0.state) \($0.options)" },
            "targets": report.targets.map { "\($0.name) test \($0.isTest) plugin \($0.type == "plugin")" },
            "syntax types": syntax?.types.map { type in
                "\(name(type.identity)) test \(type.isTest) \(type.file):\(type.line)"
            } ?? [],
            "syntax edges": syntax?.typeEdges.map(line) ?? [],
            "syntax cycles": syntax?.typeCycles.map { "\($0.number) \($0.members.map(name))" } ?? [],
            "syntax pairs": syntax?.moduleEdges.map { "\($0)" } ?? [],
            "module values": report.rollups.compactMap { rollup in
                rollup.coupling?.module.map { "\(rollup.scope) \(rollup.name) \($0)" }
            }
            .sorted(),
            "index types": index?.types.map { "\($0)" } ?? [],
            "index edges": index?.edgeLists?.typeEdges.map(line) ?? [],
            "system modules": index?.edgeLists?.systemModules.map { "\($0.module) \($0.systemModule)" } ?? [],
            "module edges": index?.moduleEdges.map { "\($0)" } ?? [],
            "type records": report.types.map(line),
            "functions": report.records.map { record in
                "\(record.key): \(record.module) \(text(record.typePath)) \(text(record.typeFile)) "
                    + "in \(text(record.parentKey))"
            }
            .sorted(),
            "record USRs": (index?.records ?? []).map { record in
                "\(record.key): \(text(record.usr)) \(text(record.usrAccessor))"
            }
            .sorted()
        ]
    }

    /// `value` as text, a dash for none.
    private static func text(_ value: (some Any)?) -> String {
        value.map { "\($0)" } ?? "-"
    }

    /// `identity`'s parts.
    private static func name(_ identity: SyntaxTypeIdentity) -> String {
        "\(identity.module)|\(identity.typePath)|\(identity.typeFile)|\(identity.kindClass)|\(identity.localTo)"
    }

    /// `edge`, but for whether it is weak, which no fact has.
    private static func line(_ edge: SyntaxTypeEdge) -> String {
        "\(name(edge.source)) -> \(name(edge.target)) \(edge.kinds.map(\.rawValue)) "
            + "\(text(edge.targetClass?.rawValue)) alias \(edge.aliasOnly) x\(edge.references) "
            + "under if \(text(edge.conditionalReferences)) \(text(edge.file)):\(text(edge.line))"
    }

    /// `edge`, but for its USRs, which no fact has.
    private static func line(_ edge: IndexTypeEdge) -> String {
        let ends = [edge.source, edge.target].map { end in
            end.map { "\($0.module)|\($0.typePath)|\(text($0.typeFile))" } ?? text(edge.fromContainer)
        }
        return "\(edge.ordinal) \(ends[0]) -> \(ends[1]) \(edge.mask) "
            + "\(text(edge.file)):\(text(edge.line)):\(text(edge.column))"
    }

    /// What of `record` the cross-check reads.
    private static func line(_ record: TypeRecord) -> String {
        "\(record.module) \(record.name) \(record.file) extension \(record.kind == .extensionDeclaration) "
            + "local \(record.isLocal) if \(record.ifConfig != nil) "
            + "\(record.range.start.line):\(record.range.start.column)-"
            + "\(record.range.end.line):\(record.range.end.column)"
    }

    /// Facts with something in every list, no two values alike where they
    /// could be taken for each other.
    static func handFacts() -> CrossCheckFacts {
        let hidden = CrossCheckSamples.fileScoped("Core", "Outer.Hidden", file: "Outer.swift")
        let local = CrossCheckSamples.local("Core", "Collector", in: "Core.make()")
        let group = CrossCheckSamples.group("Ext", "Array")
        var facts = CrossCheckFacts()
        facts.schemaVersion = 12
        facts.indexRun = CrossCheckSamples.ranIndex
        facts.targets = CrossCheckSamples.targets
        facts.syntaxTypes = [
            CrossCheckFacts.SyntaxType(identity: local, isTest: false, file: "Make.swift", line: 4),
            CrossCheckFacts.SyntaxType(identity: hidden, isTest: true, file: "Outer.swift", line: 3),
            CrossCheckFacts.SyntaxType(identity: group, isTest: false, file: "Array+Ext.swift", line: 1)
        ]
        facts.syntaxEdges = [
            CrossCheckFacts.SyntaxEdge(
                source: local,
                target: hidden,
                kinds: ["body", "stored_property"],
                targetClass: "protocol",
                aliasOnly: true,
                references: 5,
                conditionalReferences: 2,
                file: "Make.swift",
                line: 6
            ),
            CrossCheckFacts.SyntaxEdge(
                source: hidden,
                target: local,
                kinds: ["typealias"],
                targetClass: nil,
                aliasOnly: false,
                references: 1,
                conditionalReferences: nil,
                file: nil,
                line: nil
            )
        ]
        facts.syntaxCycles = [[local, hidden]]
        facts.syntaxPairs = [CrossCheckSamples.pair("Ext", "Core", facts: 3, conditional: 1)]
        facts.moduleValues = ["Ext": CrossCheckSamples.values(ceAll: 4, cePackage: 3, caDirect: 2, caTests: 1)]
        addIndex(naming: hidden, to: &facts)
        facts.typeRecords = [
            CrossCheckSamples.record(of: local, file: "Make.swift", lines: 4...8, ifConfig: true),
            CrossCheckFactsGen.sparkExtension
        ]
        facts.functionTypes = functionTypes
        return facts
    }

    /// Adds the index side to `facts`: the type `hidden`, an owner's row and
    /// a container's to it, a system module and a module edge.
    private static func addIndex(naming hidden: SyntaxTypeIdentity, to facts: inout CrossCheckFacts) {
        facts.indexTypes = [CrossCheckSamples.indexType(hidden, usr: "s:hidden", cycle: 7)]
        facts.typeEdges = [
            CrossCheckSamples.row(CrossCheckSamples.nominal("Ext", "Delta"), hidden, mask: [.edge, .otherTarget]),
            CrossCheckFacts.TypeEdge(
                target: CrossCheckSamples.key(hidden),
                source: nil,
                container: "file:Free.swift",
                mask: [.sameTarget, .implicit],
                file: nil,
                line: nil,
                column: nil
            )
        ]
        facts.systemModules = [IndexSystemModule(module: "Core", systemModule: "Foundation")]
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Ext", toModule: "Kit", kind: .dependency, references: nil, files: 2)
        ]
    }

    @Test("the Coupling fixture's facts, written, give every part of its T1 report the cross-check reads")
    func fixtureParts() async throws {
        try await CouplingFixtureScan.indexedOnFixtureTable().run { _, outcome in
            let scanned = Self.parts(of: outcome.report)
            let facts = CrossCheckFacts(report: outcome.report)
            let written = try ReportWriter.report(of: facts, usrs: outcome.report.index?.records ?? [])
            let found = Self.parts(of: written)
            let ends = Self.localEnds(of: outcome.report, among: facts.localTypes)

            #expect(written.schemaVersion == outcome.report.schemaVersion)
            for (part, lines) in scanned.sorted(by: { $0.key < $1.key }) {
                #expect(lines.isEmpty == false, "\(part)")
                #expect(found[part] == lines, "\(part)")
            }
            #expect(ends.isEmpty == false && Self.localEnds(of: written, among: facts.localTypes) == ends)
        }
    }

    @Test("hand-built facts, written, give the parts written out, each value in its place")
    func handParts() throws {
        let report = try ReportWriter.report(of: Self.handFacts(), usrs: [])
        let hidden = "Core|Outer.Hidden|Outer.swift|nominal|"
        let local = "Core|Collector||nominal|Core.make()"
        let parts = Self.parts(of: report)

        #expect(report.schemaVersion == 12)
        #expect(parts["targets"] == [
            "Core test false plugin false", "CoreTests test true plugin false", "Ext test false plugin false",
            "Plug test false plugin true"
        ])
        #expect(parts["syntax types"] == [
            "\(local) test false Make.swift:4", "\(hidden) test true Outer.swift:3",
            "Ext|Array||group| test false Array+Ext.swift:1"
        ])
        #expect(parts["syntax edges"] == [
            "\(local) -> \(hidden) [\"body\", \"stored_property\"] protocol alias true x5 under if 2 Make.swift:6",
            "\(hidden) -> \(local) [\"typealias\"] - alias false x1 under if - -:-"
        ])
        #expect(parts["syntax cycles"] == ["1 \([local, hidden])"])
        #expect(report.syntaxCoupling?.types.map(\.cycle) == [1, 1, nil])
        #expect(report.syntaxCoupling?.moduleEdges == Self.handFacts().syntaxPairs)
        #expect(report.rollups.map(\.name) == ["Core", "CoreTests", "Ext", "Plug", "production", "tests"])
        #expect(report.rollups.map { $0.coupling?.module?.ceAll } == [nil, nil, 4, nil, nil, nil])
        #expect(parts["index edges"] == [
            "0 Ext|Delta|- -> Core|Outer.Hidden|Outer.swift [\"edge\", \"otherTarget\"] Delta.swift:7:3",
            "1 file:Free.swift -> Core|Outer.Hidden|Outer.swift [\"sameTarget\", \"implicit\"] -:-:-"
        ])
        #expect(report.index?.edgeLists?.typeEdges.map(\.target.usr) == ["s:hidden", "s:hidden"])
        #expect(parts["record USRs"] == [
            "Core.make() / inner(): s:record:Core.make() / inner() -", "Core.make(): s:record:Core.make() -"
        ])
        #expect(parts["system modules"] == ["Core Foundation"])
        #expect(report.index?.types.map(\.cycle) == [7])
        #expect(report.index?.moduleEdges.map(\.toModule) == ["Kit"])
        #expect(parts["type records"] == [
            "Core Collector Make.swift extension false local true if true 4:1-8:2",
            "Core Beta Beta+Ext.swift extension true local false if false 1:1-3:2"
        ])
        #expect(parts["functions"] == [
            "Core.make() / inner(): Core - - in Core.make()", "Core.make(): Core Outer.Hidden Outer.swift in -"
        ])
    }

    @Test("a report has an index block only when the run ran, and its two lists only when an `edges:` rule did")
    func indexBlocks() throws {
        var facts = Self.handFacts()
        facts.indexRun = CollectorStatus(name: "index", state: .ran, version: nil, reason: nil, options: [])
        let ruleless = try ReportWriter.report(of: facts, usrs: [])
        #expect(ruleless.index?.types == facts.indexTypes && ruleless.index?.edgeLists == nil)
        #expect(ruleless.collectors.map(\.name) == ["build", "index", "periphery"])

        facts.indexRun = CollectorStatus(name: "index", state: .skipped, version: nil, reason: nil, options: [])
        let skipped = try ReportWriter.report(of: facts, usrs: [])
        #expect(skipped.index == nil && skipped.collectors.contains { $0 == facts.indexRun })

        facts.indexRun = nil
        let absent = try ReportWriter.report(of: facts, usrs: [])
        #expect(absent.index == nil && absent.collectors.map(\.name) == ["build", "periphery"])
    }

    @Test("a written report reads back from its JSON the same, and a kind no edge has isn't written")
    func writtenJSON() throws {
        var facts = Self.handFacts()
        let report = try ReportWriter.report(of: facts, usrs: [])
        let data = try JSONEncoder().encode(report)
        #expect(try JSONDecoder().decode(ScanReport.self, from: data) == report)

        let edge = facts.syntaxEdges[0]
        facts.syntaxEdges = [CrossCheckSamples.edge(edge.source, edge.target, kinds: ["friendship"], aliasOnly: false)]
        #expect(throws: ReportWriter.UnknownText.self) { try ReportWriter.report(of: facts, usrs: []) }
    }
}
