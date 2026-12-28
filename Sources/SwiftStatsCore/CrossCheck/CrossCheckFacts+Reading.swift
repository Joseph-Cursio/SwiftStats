//
//  CrossCheckFacts+Reading.swift
//  SwiftStatsCore
//
//  How the cross-check's facts are read from a scan report (M7b, design
//  §6.1): its `syntaxCoupling` block, its module-scope roll-ups' module
//  values, its `index` block (M7b's lists when the block holds them), its
//  `index` collector run, its targets, type records and function records.
//  A scan writes those lists exactly when its run held an `edges:` rule
//  (§5.4), so the run's options aren't read for them here. A fresh scan's
//  blocks are built from the rows it writes, so a fresh report and a
//  stored one read the same facts.
//

extension CrossCheckFacts {
    /// The facts `report` holds: its syntax coupling, module roll-ups,
    /// index results and `index` run, targets, type records and function
    /// records.
    init(report: ScanReport) {
        schemaVersion = report.schemaVersion
        indexRun = report.collectors.first { $0.name == IndexAdapter.name }
        targets = report.targets.map { Target(name: $0.name, isTest: $0.isTest, isPlugin: $0.type == "plugin") }
        if let syntax = report.syntaxCoupling {
            syntaxTypes = syntax.types.map { type in
                SyntaxType(identity: type.identity, isTest: type.isTest, file: type.file, line: type.line)
            }
            syntaxEdges = syntax.typeEdges.map(SyntaxEdge.init)
            syntaxCycles = syntax.typeCycles.map(\.members)
            syntaxPairs = syntax.moduleEdges
        }
        for rollup in report.rollups where rollup.scope == .module {
            if let values = rollup.coupling?.module {
                moduleValues[rollup.name] = values
            }
        }
        if let index = report.index {
            indexTypes = index.types
            moduleEdges = index.moduleEdges
            let types = LocalTypes(syntaxTypes, indexTypes: index.types, records: index.records)
            localTypes = types
            typeEdges = (index.edgeLists?.typeEdges ?? []).map { TypeEdge($0, localTypes: types) }
            systemModules = index.edgeLists?.systemModules ?? []
        }
        typeRecords = report.types.map(TypeRecord.init)
        for record in report.records {
            functionTypes[record.key] = FunctionType(
                module: record.module,
                typePath: record.typePath,
                typeFile: record.typeFile,
                parentKey: record.parentKey
            )
        }
    }
}

extension CrossCheckFacts.SyntaxEdge {
    /// The facts of the stored `edge`.
    init(_ edge: SyntaxTypeEdge) {
        self.init(
            source: edge.source,
            target: edge.target,
            kinds: edge.kinds.map(\.rawValue),
            targetClass: edge.targetClass?.rawValue,
            aliasOnly: edge.aliasOnly,
            references: edge.references,
            conditionalReferences: edge.conditionalReferences,
            file: edge.file,
            line: edge.line
        )
    }
}

extension CrossCheckFacts.TypeEdge {
    /// The facts of the `index` block's `edge`, by M7's keys, a local type's
    /// with its function when `localTypes` has it; a mask name no bit has
    /// reads as no bit.
    init(_ edge: IndexTypeEdge, localTypes: CrossCheckFacts.LocalTypes) {
        self.init(
            target: localTypes.key(CrossCheckKey(edge.target), usr: edge.target.usr),
            source: edge.source.map { localTypes.key(CrossCheckKey($0), usr: $0.usr) },
            container: edge.fromContainer,
            mask: TypeEdgeMask(names: edge.mask) ?? [],
            file: edge.file,
            line: edge.line,
            column: edge.column
        )
    }
}

extension CrossCheckFacts.TypeRecord {
    /// The facts of the scan's `record`.
    init(_ record: TypeRecord) {
        self.init(
            module: record.module,
            name: record.name,
            file: record.file,
            isExtension: record.kind == .extensionDeclaration,
            isLocal: record.isLocal,
            range: record.range,
            hasIfConfig: record.ifConfig != nil
        )
    }
}
