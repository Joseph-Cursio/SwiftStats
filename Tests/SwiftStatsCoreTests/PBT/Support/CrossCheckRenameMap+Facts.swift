//
//  CrossCheckRenameMap+Facts.swift
//  SwiftStatsCoreTests
//
//  The cross-check's facts under new names. Every list keeps its order.
//

@testable import SwiftStatsCore

extension CrossCheckRenameMap {
    /// `facts` under the new names.
    func facts(_ facts: CrossCheckFacts) -> CrossCheckFacts {
        var renamed = facts
        renamed.targets = facts.targets.map { target in
            CrossCheckFacts.Target(name: words(target.name), isTest: target.isTest, isPlugin: target.isPlugin)
        }
        renamed.syntaxTypes = facts.syntaxTypes.map { type in
            CrossCheckFacts.SyntaxType(
                identity: identity(type.identity), isTest: type.isTest, file: type.file, line: type.line
            )
        }
        renamed.syntaxEdges = facts.syntaxEdges.map(edge)
        renamed.syntaxCycles = facts.syntaxCycles.map { $0.map(identity) }
        renamed.syntaxPairs = facts.syntaxPairs.map(pair)
        renamed.moduleValues = Dictionary(uniqueKeysWithValues: facts.moduleValues.map { (words($0.key), $0.value) })
        renamed.indexTypes = facts.indexTypes.map(row)
        renamed.tellApart(facts.localTypes.byUSR.mapValues(identity))
        renamed.typeEdges = facts.typeEdges.map(edge)
        renamed.systemModules = facts.systemModules.map { module in
            IndexSystemModule(module: words(module.module), systemModule: words(module.systemModule))
        }
        renamed.moduleEdges = facts.moduleEdges.map { edge in
            IndexModuleEdge(
                fromModule: words(edge.fromModule),
                toModule: words(edge.toModule),
                kind: edge.kind,
                references: edge.references,
                files: edge.files
            )
        }
        renamed.typeRecords = facts.typeRecords.map(record)
        renamed.functionTypes = Dictionary(uniqueKeysWithValues: facts.functionTypes.map { function in
            (key(function.key), self.function(function.value))
        })
        return renamed
    }

    /// A syntax type's identity.
    private func identity(_ identity: SyntaxTypeIdentity) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: words(identity.module),
            typePath: words(identity.typePath),
            typeFile: identity.typeFile,
            kindClass: identity.kindClass,
            localTo: key(identity.localTo)
        )
    }

    /// An index type's key.
    private func key(_ key: CrossCheckKey) -> CrossCheckKey {
        CrossCheckKey(
            module: words(key.module),
            typePath: words(key.typePath),
            typeFile: key.typeFile,
            kindClass: key.kindClass,
            localTo: self.key(key.localTo)
        )
    }

    /// A syntax edge.
    private func edge(_ edge: CrossCheckFacts.SyntaxEdge) -> CrossCheckFacts.SyntaxEdge {
        CrossCheckFacts.SyntaxEdge(
            source: identity(edge.source),
            target: identity(edge.target),
            kinds: edge.kinds,
            targetClass: edge.targetClass,
            aliasOnly: edge.aliasOnly,
            references: edge.references,
            conditionalReferences: edge.conditionalReferences,
            file: edge.file,
            line: edge.line
        )
    }

    /// One of M7's rows of an edge.
    private func edge(_ edge: CrossCheckFacts.TypeEdge) -> CrossCheckFacts.TypeEdge {
        CrossCheckFacts.TypeEdge(
            target: key(edge.target),
            source: edge.source.map(key),
            container: edge.container.map(key),
            mask: edge.mask,
            file: edge.file,
            line: edge.line,
            column: edge.column
        )
    }

    /// An import pair.
    private func pair(_ pair: SyntaxModuleEdge) -> SyntaxModuleEdge {
        SyntaxModuleEdge(
            fromModule: words(pair.fromModule),
            toModule: words(pair.toModule),
            facts: pair.facts,
            conditionalFacts: pair.conditionalFacts,
            exportedFacts: pair.exportedFacts,
            conditions: pair.conditions,
            files: pair.files
        )
    }

    /// M7's row of a type.
    private func row(_ row: IndexTypeRow) -> IndexTypeRow {
        IndexTypeRow(
            module: words(row.module),
            typePath: words(row.typePath),
            typeFile: row.typeFile,
            usr: row.usr,
            referrersSameModule: row.referrersSameModule,
            referrersOtherModules: row.referrersOtherModules,
            referrersTests: row.referrersTests,
            cycle: row.cycle
        )
    }

    /// A type record.
    private func record(_ record: CrossCheckFacts.TypeRecord) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: words(record.module),
            name: words(record.name),
            file: record.file,
            isExtension: record.isExtension,
            isLocal: record.isLocal,
            range: record.range,
            hasIfConfig: record.hasIfConfig
        )
    }

    /// A function record's type and parent.
    private func function(_ function: CrossCheckFacts.FunctionType) -> CrossCheckFacts.FunctionType {
        CrossCheckFacts.FunctionType(
            module: words(function.module),
            typePath: function.typePath.map(words),
            typeFile: function.typeFile,
            parentKey: function.parentKey.map(key)
        )
    }
}
