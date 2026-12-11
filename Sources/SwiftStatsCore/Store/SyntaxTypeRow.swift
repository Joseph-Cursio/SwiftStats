//
//  SyntaxTypeRow.swift
//  SwiftStatsCore
//
//  The `syntaxType` table (store v7, M7b, design §2.3, §7.1): one row per
//  syntax type of a snapshot, by its ordinal in identity order, which its
//  edges name it by. The identity's empty parts are '', so the identity is
//  unique; the kinds and the null reason are held by SwiftCodeMetrics' raw
//  values, and the unresolved and ambiguous names as JSON arrays. A column
//  that doesn't read as what it holds is damaged coupling, never a
//  decoding error.
//

import GRDB

/// One syntax type, as one row.
struct SyntaxTypeRow: Codable, Equatable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "syntaxType"

    /// The snapshot.
    var snapshotId: Int64
    /// Its place in identity order, from 0.
    var ordinal: Int
    /// The type's target.
    var module: String
    /// Its SwiftCodeMetrics path, joined with `.`.
    var typePath: String
    /// Its file when file-scoped; '' otherwise.
    var typeFile: String
    /// `nominal` or `extensionGroup`.
    var kindClass: String
    /// Its enclosing function's key when local; '' otherwise.
    var localTo: String
    /// SwiftCodeMetrics' kind, by raw value.
    var kind: String
    /// Whether its target holds tests.
    var isTest: Bool
    /// Where to look: the file.
    var file: String
    /// Where to look: the line.
    var line: Int
    /// SwiftCodeMetrics' NOM.
    var nom: Int
    /// Instance members.
    var instanceMembers: Int
    /// Static members.
    var staticMembers: Int
    /// Initialisers.
    var initialisers: Int
    /// Computed properties.
    var computedProperties: Int
    /// Subscripts.
    var subscripts: Int
    /// Own stored instance properties.
    var noa: Int
    /// Enum cases; null when it isn't an enum.
    var caseCount: Int?
    /// WMC by cognitive complexity.
    var wmcCognitive: Int
    /// WMC by decision count.
    var wmcDecisions: Int
    /// Whether the weights are a protocol's defaults.
    var wmcIsDefaults: Bool
    /// LCOM4; null when a reason is.
    var lcom4: Int?
    /// Why LCOM4 isn't defined, by raw value; null when it is.
    var lcom4NullReason: String?
    /// `ce`, the sum of the four classes.
    var ceTotal: Int
    /// Concrete types named.
    var ceConcrete: Int
    /// Protocols named.
    var ceProtocol: Int
    /// SwiftUI views named.
    var ceView: Int
    /// Namespaces named.
    var ceNamespace: Int
    /// The family's targets, collapsed to outermost types.
    var ceFamily: Int
    /// Own-family types named.
    var internalRefs: Int
    /// Distinct external names.
    var externalNameCount: Int
    /// Distinct platform names.
    var platformNameCount: Int
    /// Distinct module types with an edge to it.
    var caWithinModule: Int
    /// The unresolved names, as a JSON array.
    var unresolvedTypeRefs: String
    /// The ambiguous names, as a JSON array.
    var ambiguousTypeRefs: String
    /// Whether a known attached macro is on it or a member.
    var hasKnownAttachedMacro: Bool
    /// Its syntax cycle's number; null when in none.
    var cycle: Int?

    /// The row for `type`, at `ordinal`, in snapshot `snapshotId`.
    init(_ type: SyntaxTypeValues, ordinal: Int, snapshotId: Int64) {
        self.snapshotId = snapshotId
        self.ordinal = ordinal
        module = type.module
        typePath = type.typePath
        typeFile = type.typeFile
        kindClass = type.kindClass.rawValue
        localTo = type.localTo
        kind = type.kind.rawValue
        isTest = type.isTest
        file = type.file
        line = type.line
        nom = type.nom
        instanceMembers = type.instanceMembers
        staticMembers = type.staticMembers
        initialisers = type.initialisers
        computedProperties = type.computedProperties
        subscripts = type.subscripts
        noa = type.noa
        caseCount = type.caseCount
        wmcCognitive = type.wmcCognitive
        wmcDecisions = type.wmcDecisions
        wmcIsDefaults = type.wmcIsDefaults
        lcom4 = type.lcom4
        lcom4NullReason = type.lcom4NullReason?.rawValue
        ceTotal = type.ceTotal
        ceConcrete = type.ceConcrete
        ceProtocol = type.ceProtocol
        ceView = type.ceView
        ceNamespace = type.ceNamespace
        ceFamily = type.ceFamily
        internalRefs = type.internalRefs
        externalNameCount = type.externalNameCount
        platformNameCount = type.platformNameCount
        caWithinModule = type.caWithinModule
        unresolvedTypeRefs = RowJSON.text(type.unresolvedTypeRefs)
        ambiguousTypeRefs = RowJSON.text(type.ambiguousTypeRefs)
        hasKnownAttachedMacro = type.hasKnownAttachedMacro
        cycle = type.cycle
    }

    /// The type this row holds; it throws `RowJSON.Unreadable` when an
    /// enum column holds no known raw value or a JSON column doesn't read.
    func values() throws -> SyntaxTypeValues {
        SyntaxTypeValues(
            module: module,
            typePath: typePath,
            typeFile: typeFile,
            kindClass: try RowJSON.named(SyntaxTypeIdentity.KindClass.self, from: kindClass),
            localTo: localTo,
            kind: try RowJSON.named(SyntaxTypeValues.Kind.self, from: kind),
            isTest: isTest,
            file: file,
            line: line,
            nom: nom,
            instanceMembers: instanceMembers,
            staticMembers: staticMembers,
            initialisers: initialisers,
            computedProperties: computedProperties,
            subscripts: subscripts,
            noa: noa,
            caseCount: caseCount,
            wmcCognitive: wmcCognitive,
            wmcDecisions: wmcDecisions,
            wmcIsDefaults: wmcIsDefaults,
            lcom4: lcom4,
            lcom4NullReason: try lcom4NullReason.map { try RowJSON.named(SyntaxTypeValues.NullReason.self, from: $0) },
            ceTotal: ceTotal,
            ceConcrete: ceConcrete,
            ceProtocol: ceProtocol,
            ceView: ceView,
            ceNamespace: ceNamespace,
            ceFamily: ceFamily,
            internalRefs: internalRefs,
            externalNameCount: externalNameCount,
            platformNameCount: platformNameCount,
            caWithinModule: caWithinModule,
            unresolvedTypeRefs: try RowJSON.names(unresolvedTypeRefs),
            ambiguousTypeRefs: try RowJSON.names(ambiguousTypeRefs),
            hasKnownAttachedMacro: hasKnownAttachedMacro,
            cycle: cycle
        )
    }
}
