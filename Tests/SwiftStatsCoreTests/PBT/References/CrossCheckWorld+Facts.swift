//
//  CrossCheckWorld+Facts.swift
//  SwiftStatsCoreTests
//
//  Writes a `CrossCheckWorld` as the cross-check's input. The kinds the
//  planted causes state are left out: the input is the two sides' facts
//  alone.
//
//  Which local types both sides name the function of is a fact the product
//  reads from the types and the functions' USRs, and this has it read a
//  world's (`CrossCheckFacts.LocalTypes`). The world's items don't come from
//  that: a label says which types share a key, as an entry states it
//  (`+Functions`), and `CrossCheckWorldGenTests` holds the two against the
//  design's sentence.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// The world as the cross-check reads it.
    var facts: CrossCheckFacts {
        let pairs = syntaxPairs
        var written = CrossCheckFacts()
        written.indexRun = CrossCheckSamples.ranIndex
        written.targets = targets
        written.syntaxTypes = syntaxTypes
        written.syntaxEdges = syntaxEdges
        written.syntaxCycles = syntaxCycles
        written.syntaxPairs = imports
        written.moduleValues = Dictionary(
            uniqueKeysWithValues: targets.map { ($0.name, storedValues(of: $0.name, from: pairs)) }
        )
        written.indexTypes = indexTypeRows
        written.localTypes = CrossCheckFacts.LocalTypes(
            syntaxTypes,
            indexTypes: written.indexTypes,
            records: functionUSRs
        )
        written.typeEdges = typeEdgeRows(written.localTypes)
        written.systemModules = systemModules
        written.moduleEdges = moduleEdges
        written.typeRecords = records
        written.functionTypes = functions
        return written
    }

    /// M7's row of each USR.
    private var indexTypeRows: [IndexTypeRow] {
        let cycles = indexCycles
        let rows = Dictionary(grouping: indexLinks, by: \.target)
        return indexNodes.map { node in
            let referrers = rows[node.usr] ?? []
            let file = node.identity.typeFile
            return IndexTypeRow(
                module: node.identity.module,
                typePath: node.identity.typePath,
                typeFile: file.isEmpty ? nil : file,
                usr: node.usr,
                referrersSameModule: referrers.count { $0.mask.contains(.sameTarget) },
                referrersOtherModules: referrers.count { $0.mask.contains(.otherTarget) },
                referrersTests: 0,
                cycle: cycles.firstIndex { $0.contains(node.usr) }.map { $0 + 1 }
            )
        }
    }

    /// M7's row of each referrer, its types' keys with the functions that
    /// `localTypes` has.
    private func typeEdgeRows(_ localTypes: CrossCheckFacts.LocalTypes) -> [CrossCheckFacts.TypeEdge] {
        let key = { (usr: String, identity: SyntaxTypeIdentity) in
            localTypes.key(CrossCheckKey(identity), usr: usr)
        }
        let nodes = Dictionary(uniqueKeysWithValues: indexNodes.map { ($0.usr, $0.identity) })
        return indexLinks.enumerated().compactMap { place, row in
            guard let target = nodes[row.target] else {
                return nil
            }
            return CrossCheckFacts.TypeEdge(
                target: key(row.target, target),
                source: row.source.flatMap { usr in nodes[usr].map { key(usr, $0) } },
                container: row.container,
                mask: row.mask,
                file: row.file,
                line: place + 1,
                column: 1
            )
        }
    }

    /// The syntax side's stored values of `module`, whose imports are among
    /// `pairs`.
    private func storedValues(of module: String, from pairs: Set<Arrow>) -> SyntaxModuleValues {
        let values = syntaxValues(of: module, from: pairs)
        let count = { (name: String) in Int(values[name] ?? 0) }
        return SyntaxModuleValues(
            ceAll: count("ceAll"),
            cePackage: count("cePackage"),
            ceWithReexports: count("cePackage"),
            caDirect: count("caDirect"),
            caWithReexports: count("caDirect"),
            caTests: count("caTests"),
            instability: values["instability"],
            importPairs: imports.count { $0.fromModule == module }
        )
    }
}
