//
//  StoreDowngrade.swift
//  SwiftStatsCoreTests
//
//  SQL that takes a store back to before migration v12 (issue 180), v11 (issue 182), v10
//  (issue 147), v9 (issue 65), v8 (issue 57), v7 (M7b), v6 (M7), v5 (M6) or
//  v4 (M5), so tests can check that a store written by an earlier SwiftStats
//  migrates.
//  Each later migration has to be undone before an earlier one, or GRDB
//  would run the earlier one again with the later one still recorded.
//

@testable import SwiftStatsCore

/// Statements undoing store migrations.
enum StoreDowngrade {
    /// Statements dropping the column v12 adds and forgetting it ran,
    /// leaving `user_version` for the caller to set.
    static let undoingVersion12 = [
        "ALTER TABLE familyHistory DROP COLUMN anyTestChanges",
        "DELETE FROM grdb_migrations WHERE identifier = 'v12'"
    ]

    /// Statements dropping what v12 and v11 add and forgetting they ran,
    /// leaving `user_version` for the caller to set.
    static let undoingVersion11 = undoingVersion12 + [
        "ALTER TABLE functionCoverage DROP COLUMN inStartedPrograms",
        "DELETE FROM grdb_migrations WHERE identifier = 'v11'"
    ]

    /// Statements dropping what v12 to v10 add and forgetting they ran,
    /// leaving `user_version` for the caller to set.
    static let undoingVersion10 = undoingVersion11 + [
        "ALTER TABLE syntaxTypeEdge DROP COLUMN conditionalReferences",
        "DELETE FROM grdb_migrations WHERE identifier = 'v10'"
    ]

    /// The columns v9 adds, by table.
    static let markerColumns = [
        "coverageLine": ["markers", "generated"],
        "coverageAttachment": ["useCovered", "useTotal", "generated"]
    ]

    /// Statements dropping what v12 to v9 add and forgetting they ran,
    /// leaving `user_version` for the caller to set.
    static let undoingVersion9 = undoingVersion10 + markerColumns.flatMap { table, columns in
        columns.map { "ALTER TABLE \(table) DROP COLUMN \($0)" }
    } + ["DELETE FROM grdb_migrations WHERE identifier = 'v9'"]

    /// Statements dropping what v12 to v8 add and forgetting they ran,
    /// leaving `user_version` for the caller to set.
    static let undoingVersion8 = undoingVersion9 + [
        "ALTER TABLE functionCoverage DROP COLUMN directTests",
        "DELETE FROM grdb_migrations WHERE identifier = 'v8'"
    ]

    /// The tables v7 adds.
    static let couplingTables = [
        "syntaxType", "syntaxTypeEdge", "syntaxModuleEdge", "syntaxUnresolvedExtension", "typeEdge",
        "indexSystemModule"
    ]
    /// The columns v7 adds to `function`.
    static let couplingFunctionColumns = [
        "couplingStatus", "fanOut", "fanOutImplicitMember", "fanOutChained", "distinctBaseNames", "macroExpansions",
        "receiverSelf", "receiverSuper", "receiverType", "receiverFree", "receiverImplicit", "receiverImplicitMember",
        "receiverChain", "receiverUnknown", "defaultedParameters", "variadicParameters", "inoutParameters",
        "closureParameters", "escapingClosureParameters", "globalRefs", "mutableGlobalRefs", "staticRefs",
        "mutableStaticRefs", "singletonRefs", "commonCouplingNames"
    ]

    /// Statements dropping what v12 to v7 add (their indexes go with their
    /// table) and forgetting they ran, leaving `user_version` for the
    /// caller to set.
    static let undoingVersion7 = undoingVersion8 + couplingTables.map { "DROP TABLE \($0)" }
        + couplingFunctionColumns.map { "ALTER TABLE function DROP COLUMN \($0)" }
        + ["DELETE FROM grdb_migrations WHERE identifier = 'v7'"]

    /// The tables v6 adds.
    static let indexTables = [
        "indexScan", "indexUnit", "indexFile", "usrDisagreement", "moduleEdge", "typeIndex", "familyReference",
        "familyTypeReference", "couplingPair", "buildScan", "timingAttachment", "deadScan", "deadDeclaration",
        "deadRecord", "deadLines"
    ]
    /// The columns v6 adds to `function`.
    static let indexFunctionColumns = [
        "usr", "usrAccessor", "usrReason", "witness", "referrersSameModule", "referrersOtherModules",
        "referrersTests", "testReferrers", "typeCheckMilliseconds", "slowestExpressionMilliseconds"
    ]

    /// Statements dropping what v12 to v6 add (their indexes go with their
    /// table) and forgetting they ran, leaving `user_version` for the
    /// caller to set.
    static let undoingVersion6 = undoingVersion7 + indexTables.map { "DROP TABLE \($0)" }
        + indexFunctionColumns.map { "ALTER TABLE function DROP COLUMN \($0)" }
        + ["DELETE FROM grdb_migrations WHERE identifier = 'v6'"]

    /// The tables v5 adds.
    static let mutationTables = ["mutationScan", "mutationRun", "mutationFile", "mutationSuspect", "mutant"]

    /// Statements dropping what v12 to v5 add (their indexes go with
    /// their table) and forgetting they ran, leaving `user_version` for the
    /// caller to set.
    static let undoingVersion5 = undoingVersion6 + mutationTables.map { "DROP TABLE \($0)" }
        + ["DELETE FROM grdb_migrations WHERE identifier = 'v5'"]

    /// The tables v4 adds.
    static let coverageTables = [
        "coverageRun", "functionCoverage", "coverageAttachment", "coverageLine", "coverageUnmapped"
    ]
    /// The columns v4 adds to `function`.
    static let functionColumns = ["access", "typePath", "typeFile"]

    /// Statements dropping what v12 to v4 add and forgetting they
    /// ran, leaving `user_version` for the caller to set.
    static let undoingVersion4 = undoingVersion5 + coverageTables.map { "DROP TABLE \($0)" }
        + functionColumns.map { "ALTER TABLE function DROP COLUMN \($0)" }
        + ["DELETE FROM grdb_migrations WHERE identifier = 'v4'"]

    /// `rows` as a store taken back before v7 reads them once it migrates
    /// again: the coupling columns went with the downgrade, so no row has
    /// coupling.
    static func withoutCoupling(_ rows: [FunctionRow]) -> [FunctionRow] {
        rows.map { row in
            var bare = row
            bare.coupling = nil
            return bare
        }
    }
}
