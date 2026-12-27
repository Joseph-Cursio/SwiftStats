//
//  CrossCheckWorld+Imports.swift
//  SwiftStatsCoreTests
//
//  The edits of a `CrossCheckWorld`'s imports and module values.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// Puts `facts` of the imports of `imported` by `importer` under an
    /// `#if`.
    mutating func putImportUnderCondition(_ importer: String, _ imported: String, facts: Int) {
        changeImport(importer, imported) { pair in
            SyntaxModuleEdge(
                fromModule: pair.fromModule,
                toModule: pair.toModule,
                facts: pair.facts,
                conditionalFacts: facts,
                exportedFacts: pair.exportedFacts,
                conditions: ["DEBUG"],
                files: pair.files
            )
        }
    }

    /// Makes the import of `imported` by `importer` an `@_exported` one,
    /// adding it to both sides when neither has it.
    mutating func exportImport(_ importer: String, _ imported: String) {
        if hasPair(importer, imported) == false {
            agreeImport(importer, imported)
        }
        changeImport(importer, imported) { pair in
            SyntaxModuleEdge(
                fromModule: pair.fromModule,
                toModule: pair.toModule,
                facts: pair.facts,
                conditionalFacts: pair.conditionalFacts,
                exportedFacts: pair.facts,
                conditions: pair.conditions,
                files: pair.files
            )
        }
    }

    /// Replaces the import of `imported` by `importer` by what `change`
    /// makes of it.
    private mutating func changeImport(
        _ importer: String,
        _ imported: String,
        _ change: (SyntaxModuleEdge) -> SyntaxModuleEdge
    ) {
        imports = imports.map { $0.fromModule == importer && $0.toModule == imported ? change($0) : $0 }
    }

    /// Moves the stored syntax value `value` of `module` up by one.
    mutating func shift(_ value: String, of module: String) {
        shifts[ValueSlot(module: module, value: value), default: 0] += 1
    }
}
