//
//  IndexCarryPBT+Reports.swift
//  SwiftStatsCoreTests
//
//  An index block with its family references or family-type references
//  replaced, which the planted defects leaving either out compare by
//  (`IndexCarryPBT+Defects`).
//

@testable import SwiftStatsCore

extension IndexCarryPBT {
    /// `index` with `references` for its family references and
    /// `typeReferences` for its family-type references.
    static func index(
        _ index: IndexReport,
        references: [IndexFamilyReference],
        typeReferences: [IndexFamilyTypeReference]
    ) -> IndexReport {
        IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: index.records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: index.moduleEdges,
            types: index.types,
            familyReferences: references,
            familyTypeReferences: typeReferences,
            files: index.files,
            edgeLists: index.edgeLists
        )
    }
}
