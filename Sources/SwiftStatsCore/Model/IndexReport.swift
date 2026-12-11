//
//  IndexReport.swift
//  SwiftStatsCore
//
//  What the `index` collector read from the T1 build's index store, mapped
//  onto the scan (M7, design §2, §3, §9.2): the store's units by class and
//  the listed units, the library-product targets it compiled, every
//  record's USRs or the reason it has none, the definitions the join
//  counted, the disagreements, the definitions with no record, the
//  collisions the USR tells apart, the coupling the references give
//  (design §4: module edges, production types with their fan-in and USR
//  cycles, family references and family-type references), every
//  scanned file hashed after the build, and, from M7b, every non-test
//  referrer of a production type with what its references were and each
//  target's system modules (design §5.4), present exactly when the run's
//  options hold an `edges:` rule (`IndexEdgeLists`, written by
//  `IndexReport+Coding`). Absent when the collector didn't run.
//

/// A snapshot's index results, mapped to records.
public struct IndexReport: Hashable, Sendable {
    /// The store as read.
    public let store: IndexStoreSummary
    /// The library-product targets with units read, sorted.
    public let libraryModules: [String]
    /// Every record's USRs, in the scan's record order.
    public let records: [IndexRecordUSR]
    /// What the join counted.
    public let definitions: IndexDefinitions
    /// Records with several primary USRs and USRs on several records, by
    /// kind, then key, then USR.
    public let disagreements: [USRListing]
    /// Definitions with no record, by file, then position, then USR.
    public let withoutRecord: [USRListing]
    /// The records of key collisions their USRs tell apart, by key.
    public let collisions: [USRListing]
    /// The package targets' module edges, by source, then destination.
    public let moduleEdges: [IndexModuleEdge]
    /// The production types, by module, type path, file, then USR.
    public let types: [IndexTypeRow]
    /// The production families' references to each other, by source,
    /// destination, then how.
    public let familyReferences: [IndexFamilyReference]
    /// The production families' references to package types, by family,
    /// then the type's module, path and file.
    public let familyTypeReferences: [IndexFamilyTypeReference]
    /// Every scanned file, hashed after the build, by path.
    public let files: [IndexFileHash]
    /// Every non-test referrer of a production type and each target's
    /// system modules (M7b), written as `typeEdges` and `systemModules`
    /// (`IndexReport+Coding`); nil when the run's options hold no `edges:`
    /// rule.
    public let edgeLists: IndexEdgeLists?

    /// Creates a report. Fields are documented on their properties.
    public init(
        store: IndexStoreSummary,
        libraryModules: [String],
        records: [IndexRecordUSR],
        definitions: IndexDefinitions,
        disagreements: [USRListing],
        withoutRecord: [USRListing],
        collisions: [USRListing],
        moduleEdges: [IndexModuleEdge],
        types: [IndexTypeRow],
        familyReferences: [IndexFamilyReference],
        familyTypeReferences: [IndexFamilyTypeReference],
        files: [IndexFileHash],
        edgeLists: IndexEdgeLists? = nil
    ) {
        self.store = store
        self.libraryModules = libraryModules
        self.records = records
        self.definitions = definitions
        self.disagreements = disagreements
        self.withoutRecord = withoutRecord
        self.collisions = collisions
        self.moduleEdges = moduleEdges
        self.types = types
        self.familyReferences = familyReferences
        self.familyTypeReferences = familyTypeReferences
        self.files = files
        self.edgeLists = edgeLists
    }
}
