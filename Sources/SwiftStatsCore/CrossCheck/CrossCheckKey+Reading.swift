//
//  CrossCheckKey+Reading.swift
//  SwiftStatsCore
//
//  The cross-check keys of the types the scan stores (M7b, design §6.2): a
//  syntax type's identity without its local function, and an index type's
//  three-part identity, always nominal, an absent file read as empty.
//

extension CrossCheckKey {
    /// The key of the syntax type `identity`.
    init(_ identity: SyntaxTypeIdentity) {
        self.init(
            module: identity.module,
            typePath: identity.typePath,
            typeFile: identity.typeFile,
            kindClass: identity.kindClass
        )
    }

    /// The key of the index type `endpoint`.
    init(_ endpoint: IndexTypeEdge.Endpoint) {
        self.init(
            module: endpoint.module,
            typePath: endpoint.typePath,
            typeFile: endpoint.typeFile ?? "",
            kindClass: .nominal
        )
    }

    /// The key of the `typeIndex` row `row`.
    init(_ row: IndexTypeRow) {
        self.init(module: row.module, typePath: row.typePath, typeFile: row.typeFile ?? "", kindClass: .nominal)
    }
}
