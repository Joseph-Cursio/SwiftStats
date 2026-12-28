//
//  ReportWriter+Index.swift
//  SwiftStatsCoreTests
//
//  The report's `index` block (M7b design §5.4, §6.1): the facts' types,
//  module edges, type edges and system modules, each in the facts' order,
//  the last two exactly when the run's options hold an `edges:` rule.
//  A `typeEdge` row names its two ends by USR and identity, and the facts
//  keep only the key: the identity, and the function of a local type that
//  both sides name it for (§3.5). So each end has the USR of the first
//  `typeIndex` row of that identity and function, or a made-up one when there
//  is none, and two rows between the same keys have the same USRs, which a
//  store wouldn't take. A record has the USRs it is given, or a made-up one.
//

@testable import SwiftStatsCore

extension ReportWriter {
    /// What an `edges:` rule's option starts with (design §5.5).
    private static let rule = "edges:"

    /// The block holding `facts`' index side, for the report's `records`,
    /// with the USRs that `usrs` give them.
    static func index(
        of facts: CrossCheckFacts,
        records: [FunctionRecord],
        usrs: [IndexRecordUSR]
    ) -> IndexReport {
        let given = Dictionary(usrs.map { ($0.key, $0) }) { first, _ in first }
        let hasRule = facts.indexRun?.options.contains { $0.hasPrefix(rule) } == true
        return IndexReport(
            store: IndexStoreSummary(
                layout: IndexStoreSummary.swiftBuildLayout,
                counts: IndexUnitCounts([], quarantined: 0),
                records: 0,
                occurrences: 0,
                units: []
            ),
            libraryModules: [],
            records: records.map { record in
                given[record.key] ?? IndexRecordUSR(
                    key: record.key,
                    usr: "s:record:\(record.key)",
                    usrAccessor: nil,
                    reason: nil,
                    coupling: nil
                )
            },
            definitions: IndexDefinitions(joined: records.count, implicit: 0, secondary: 0, objc: 0),
            disagreements: [],
            withoutRecord: [],
            collisions: [],
            moduleEdges: facts.moduleEdges,
            types: facts.indexTypes,
            familyReferences: [],
            familyTypeReferences: [],
            files: [],
            edgeLists: hasRule
                ? IndexEdgeLists(typeEdges: typeEdges(of: facts), systemModules: facts.systemModules)
                : nil
        )
    }

    /// `facts`' type edges, each row's ordinal its place, from 0.
    private static func typeEdges(of facts: CrossCheckFacts) -> [IndexTypeEdge] {
        let held = facts.indexTypes.map { row in
            (
                CrossCheckKey(
                    module: row.module,
                    typePath: row.typePath,
                    typeFile: row.typeFile ?? "",
                    kindClass: .nominal,
                    localTo: facts.localTypes.byUSR[SpelledName(row.usr)]?.localTo ?? ""
                ),
                row.usr
            )
        }
        let usrs = Dictionary(held) { first, _ in first }
        let end = { (key: CrossCheckKey) in
            IndexTypeEdge.Endpoint(
                usr: usrs[key] ?? "s:type:\(key.module).\(key.typePath)",
                module: key.module,
                typePath: key.typePath,
                typeFile: key.typeFile.isEmpty ? nil : key.typeFile
            )
        }
        return facts.typeEdges.enumerated().map { place, row in
            IndexTypeEdge(
                ordinal: place,
                target: end(row.target),
                source: row.source.map(end),
                fromContainer: row.container,
                mask: row.mask.names,
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
    }
}
