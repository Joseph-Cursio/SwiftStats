//
//  StoreMigrations+Coupling.swift
//  SwiftStatsCore
//
//  Store v7 (M7b, design §7.1): the syntax side's coupling and the index's
//  type edges. `function` gains each record's 25 SwiftCodeMetrics coupling
//  columns; `syntaxType`, `syntaxTypeEdge`, `syntaxModuleEdge` and
//  `syntaxUnresolvedExtension` hold the rest of the `syntaxCoupling` block,
//  which every scan writes; `typeEdge` and `indexSystemModule` hold the
//  index's referrer pairs and each target's system modules, written with
//  the `index` rows. Snapshots stored before it get nulls in the new
//  columns and no rows in the new tables: never zero for what wasn't
//  collected. Store v10 adds to each syntax edge its references inside an
//  `#if` (issue 147), null in the rows before it.
//

import GRDB

extension StoreMigrations {
    /// The columns v7 adds to `function`, with their types: the status and
    /// the common names as text, the 23 counts as integers.
    static let couplingFunctionColumns: [(name: String, type: Database.ColumnType)] =
        [("couplingStatus", .text)]
            + [
                "fanOut", "fanOutImplicitMember", "fanOutChained", "distinctBaseNames", "macroExpansions",
                "receiverSelf", "receiverSuper", "receiverType", "receiverFree", "receiverImplicit",
                "receiverImplicitMember", "receiverChain", "receiverUnknown", "defaultedParameters",
                "variadicParameters", "inoutParameters", "closureParameters", "escapingClosureParameters",
                "globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs", "singletonRefs"
            ].map { (name: $0, type: Database.ColumnType.integer) }
            + [("commonCouplingNames", .text)]

    /// `syntaxType`'s sizes, never null.
    private static let typeCounts = [
        "nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties", "subscripts", "noa"
    ]
    /// `syntaxType`'s coupling counts.
    private static let typeCouplingCounts = [
        "ceTotal", "ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs",
        "externalNameCount", "platformNameCount", "caWithinModule"
    ]

    /// M7b: the syntax side's coupling and the index's type edges.
    static func version7(_ database: Database) throws {
        try database.alter(table: FunctionRow.databaseTableName) { table in
            for column in couplingFunctionColumns {
                table.add(column: column.name, column.type)
            }
        }
        try createSyntaxTypeTable(database)
        try createSyntaxEdgeTables(database)
        try createIndexEdgeTables(database)
        try database.execute(sql: "PRAGMA user_version = 7")
    }

    /// The `syntaxType` table: one row per syntax type, by its ordinal in
    /// identity order, its identity unique.
    private static func createSyntaxTypeTable(_ database: Database) throws {
        try database.create(table: SyntaxTypeRow.databaseTableName) { table in
            snapshotColumn(table)
            table.column("ordinal", .integer).notNull()
            for name in ["module", "typePath", "typeFile", "kindClass", "localTo", "kind"] {
                table.column(name, .text).notNull()
            }
            table.column("isTest", .boolean).notNull()
            table.column("file", .text).notNull()
            table.column("line", .integer).notNull()
            for name in typeCounts {
                table.column(name, .integer).notNull()
            }
            table.column("caseCount", .integer)
            table.column("wmcCognitive", .integer).notNull()
            table.column("wmcDecisions", .integer).notNull()
            table.column("wmcIsDefaults", .boolean).notNull()
            table.column("lcom4", .integer)
            table.column("lcom4NullReason", .text)
            for name in typeCouplingCounts {
                table.column(name, .integer).notNull()
            }
            table.column("unresolvedTypeRefs", .text).notNull()
            table.column("ambiguousTypeRefs", .text).notNull()
            table.column("hasKnownAttachedMacro", .boolean).notNull()
            table.column("cycle", .integer)
            table.primaryKey(["snapshotId", "ordinal"])
            table.uniqueKey(["snapshotId", "module", "typePath", "typeFile", "kindClass", "localTo"])
        }
    }

    /// Each syntax type edge's references inside an `#if`. Rows written
    /// before it get null: they weren't counted.
    static func version10(_ database: Database) throws {
        try database.alter(table: SyntaxTypeEdgeRow.databaseTableName) { table in
            table.add(column: "conditionalReferences", .integer)
        }
        try database.execute(sql: "PRAGMA user_version = 10")
    }

    /// The `syntaxTypeEdge`, `syntaxModuleEdge` and
    /// `syntaxUnresolvedExtension` tables. An edge names its endpoints by
    /// their `syntaxType` ordinals in the same snapshot.
    private static func createSyntaxEdgeTables(_ database: Database) throws {
        try database.create(table: SyntaxTypeEdgeRow.databaseTableName) { table in
            snapshotColumn(table)
            table.column("fromOrdinal", .integer).notNull()
            table.column("toOrdinal", .integer).notNull()
            table.column("kinds", .text).notNull()
            table.column("targetClass", .text)
            table.column("weakOrUnowned", .boolean).notNull()
            table.column("references", .integer).notNull()
            table.column("aliasOnly", .boolean).notNull()
            table.column("file", .text)
            table.column("line", .integer)
            table.primaryKey(["snapshotId", "fromOrdinal", "toOrdinal"])
        }
        try database.create(
            index: "syntaxTypeEdgeTarget",
            on: SyntaxTypeEdgeRow.databaseTableName,
            columns: ["snapshotId", "toOrdinal"]
        )
        try database.create(table: SyntaxModuleEdgeRow.databaseTableName) { table in
            snapshotColumn(table)
            table.column("fromModule", .text).notNull()
            table.column("toModule", .text).notNull()
            for name in ["facts", "conditionalFacts", "exportedFacts"] {
                table.column(name, .integer).notNull()
            }
            table.column("conditions", .text).notNull()
            table.column("files", .integer).notNull()
            table.primaryKey(["snapshotId", "fromModule", "toModule"])
        }
        try database.create(table: SyntaxUnresolvedExtensionRow.databaseTableName) { table in
            snapshotColumn(table)
            for name in ["module", "extendedType", "file"] {
                table.column(name, .text).notNull()
            }
            table.column("line", .integer).notNull()
            table.primaryKey(["snapshotId", "module", "file", "line", "extendedType"])
        }
    }

    /// The `typeEdge` and `indexSystemModule` tables (design §5.4). A
    /// referrer is an owner type, by USR and identity, or a container, by
    /// its description; SQLite treats NULLs as distinct in the `UNIQUE`
    /// key, so the rows' writer checks a pair's uniqueness too.
    private static func createIndexEdgeTables(_ database: Database) throws {
        try database.create(table: TypeEdgeRow.databaseTableName) { table in
            snapshotColumn(table)
            table.column("ordinal", .integer).notNull()
            for name in ["toUsr", "toModule", "toTypePath", "toTypeFile"] {
                table.column(name, .text).notNull()
            }
            for name in ["fromUsr", "fromModule", "fromTypePath", "fromTypeFile", "fromContainer"] {
                table.column(name, .text)
            }
            table.column("mask", .integer).notNull()
            table.column("file", .text)
            table.column("line", .integer)
            table.column("column", .integer)
            table.primaryKey(["snapshotId", "ordinal"])
            table.uniqueKey(["snapshotId", "toUsr", "fromUsr", "fromContainer"])
        }
        try database.create(
            index: "typeEdgeTarget",
            on: TypeEdgeRow.databaseTableName,
            columns: ["snapshotId", "toModule", "toTypePath", "toTypeFile"]
        )
        try database.create(table: IndexSystemModuleRow.databaseTableName) { table in
            snapshotColumn(table)
            table.column("module", .text).notNull()
            table.column("systemModule", .text).notNull()
            table.primaryKey(["snapshotId", "module", "systemModule"])
        }
    }
}
