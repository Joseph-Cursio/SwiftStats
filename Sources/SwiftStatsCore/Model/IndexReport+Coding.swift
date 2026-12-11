//
//  IndexReport+Coding.swift
//  SwiftStatsCore
//
//  The `index` block's JSON (M7, design §9.2; M7b, design §5.4): every
//  field under its own name, and M7b's two lists (`IndexEdgeLists`) as the
//  block's own `typeEdges` and `systemModules`, both written when the
//  run's options hold an `edges:` rule and neither otherwise. A block
//  written before M7b has neither, and reads back without the lists; one
//  holding only one of the two doesn't read.
//

extension IndexReport: Codable {
    /// The block's keys.
    private enum CodingKeys: String, CodingKey {
        case store
        case libraryModules
        case records
        case definitions
        case disagreements
        case withoutRecord
        case collisions
        case moduleEdges
        case types
        case familyReferences
        case familyTypeReferences
        case files
        case typeEdges
        case systemModules
    }

    /// Reads the block from `decoder`; it throws when only one of
    /// `typeEdges` and `systemModules` is there.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let typeEdges = try container.decodeIfPresent([IndexTypeEdge].self, forKey: .typeEdges)
        let systemModules = try container.decodeIfPresent([IndexSystemModule].self, forKey: .systemModules)
        var lists: IndexEdgeLists?
        if let typeEdges, let systemModules {
            lists = IndexEdgeLists(typeEdges: typeEdges, systemModules: systemModules)
        } else if typeEdges != nil || systemModules != nil {
            throw DecodingError.dataCorruptedError(
                forKey: typeEdges == nil ? .typeEdges : .systemModules,
                in: container,
                debugDescription: "the index block holds one of typeEdges and systemModules without the other"
            )
        }
        self.init(
            store: try container.decode(IndexStoreSummary.self, forKey: .store),
            libraryModules: try container.decode([String].self, forKey: .libraryModules),
            records: try container.decode([IndexRecordUSR].self, forKey: .records),
            definitions: try container.decode(IndexDefinitions.self, forKey: .definitions),
            disagreements: try container.decode([USRListing].self, forKey: .disagreements),
            withoutRecord: try container.decode([USRListing].self, forKey: .withoutRecord),
            collisions: try container.decode([USRListing].self, forKey: .collisions),
            moduleEdges: try container.decode([IndexModuleEdge].self, forKey: .moduleEdges),
            types: try container.decode([IndexTypeRow].self, forKey: .types),
            familyReferences: try container.decode([IndexFamilyReference].self, forKey: .familyReferences),
            familyTypeReferences: try container.decode([IndexFamilyTypeReference].self, forKey: .familyTypeReferences),
            files: try container.decode([IndexFileHash].self, forKey: .files),
            edgeLists: lists
        )
    }

    /// Writes the block to `encoder`, the two lists only when held.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(store, forKey: .store)
        try container.encode(libraryModules, forKey: .libraryModules)
        try container.encode(records, forKey: .records)
        try container.encode(definitions, forKey: .definitions)
        try container.encode(disagreements, forKey: .disagreements)
        try container.encode(withoutRecord, forKey: .withoutRecord)
        try container.encode(collisions, forKey: .collisions)
        try container.encode(moduleEdges, forKey: .moduleEdges)
        try container.encode(types, forKey: .types)
        try container.encode(familyReferences, forKey: .familyReferences)
        try container.encode(familyTypeReferences, forKey: .familyTypeReferences)
        try container.encode(files, forKey: .files)
        try container.encodeIfPresent(edgeLists?.typeEdges, forKey: .typeEdges)
        try container.encodeIfPresent(edgeLists?.systemModules, forKey: .systemModules)
    }
}
