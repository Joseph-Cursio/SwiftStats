//
//  SyntaxTypeSamples.swift
//  SwiftStatsCoreTests
//
//  Hand-built syntax types, edges and blocks (M7b, design §9.2
//  `TypeDiffTests`, `CouplingRollupTests`): a production `struct` with
//  every value distinct and in no cycle, changed one value at a time by
//  the tests, and the edges and blocks that hold such types. SwiftCodeMetrics'
//  results have no public initialisers, so these are the store's own
//  model values, as `StoredSyntaxCoupling` reads them back.
//

@testable import SwiftStatsCore

/// Hand-built syntax types.
enum SyntaxTypeSamples {
    /// A type's values that tests vary, the rest fixed and distinct.
    struct Values {
        /// What SwiftCodeMetrics reads the type as.
        var kind = SyntaxTypeValues.Kind.structType
        /// Whether its target holds tests.
        var isTest = false
        /// Members.
        var nom = 6
        /// Stored instance properties.
        var noa = 2
        /// Weighted methods by cognitive complexity.
        var wmcCognitive = 9
        /// Weighted methods by decisions.
        var wmcDecisions = 7
        /// LCOM4; nil when `nullReason` says why not.
        var lcom4: Int? = 1
        /// Why LCOM4 isn't defined.
        var nullReason: SyntaxTypeValues.NullReason?
        /// `ce`, all concrete.
        var ceTotal = 3
        /// `ceFamily`.
        var ceFamily = 4
        /// `caWithinModule`.
        var caWithinModule = 5
        /// Names SwiftCodeMetrics couldn't resolve.
        var unresolved: [String] = []
        /// The syntax cycle it is in.
        var cycle: Int?
    }

    /// The identity of a nominal, non-local, not file-scoped type of
    /// `module` at `path`.
    static func identity(_ module: String, _ path: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .nominal, localTo: "")
    }

    /// The identity of a local type of `module` at `path`, inside the
    /// record `key`.
    static func identity(_ module: String, _ path: String, localTo key: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .nominal, localTo: key)
    }

    /// The identity of a file-scoped type of `module` at `path`, in `file`.
    static func identity(_ module: String, _ path: String, typeFile file: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: file, kindClass: .nominal, localTo: "")
    }

    /// The identity of the extension group of `module` at `path`.
    static func group(_ module: String, _ path: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .group, localTo: "")
    }

    /// The type `identity` with the default values.
    static func type(_ identity: SyntaxTypeIdentity) -> SyntaxTypeValues {
        type(identity, Values())
    }

    /// The type `identity` with `values`, at line 1 of `<path>.swift`.
    static func type(_ identity: SyntaxTypeIdentity, _ values: Values) -> SyntaxTypeValues {
        SyntaxTypeValues(
            module: identity.module,
            typePath: identity.typePath,
            typeFile: identity.typeFile,
            kindClass: identity.kindClass,
            localTo: identity.localTo,
            kind: identity.kindClass == .group ? .extensionGroup : values.kind,
            isTest: values.isTest,
            file: identity.typePath + ".swift",
            line: 1,
            nom: values.nom,
            instanceMembers: values.nom,
            staticMembers: 0,
            initialisers: 0,
            computedProperties: 0,
            subscripts: 0,
            noa: values.noa,
            caseCount: values.kind == .enumType ? 1 : nil,
            wmcCognitive: values.wmcCognitive,
            wmcDecisions: values.wmcDecisions,
            wmcIsDefaults: false,
            lcom4: values.lcom4,
            lcom4NullReason: values.nullReason,
            ceTotal: values.ceTotal,
            ceConcrete: values.ceTotal,
            ceProtocol: 0,
            ceView: 0,
            ceNamespace: 0,
            ceFamily: values.ceFamily,
            internalRefs: 0,
            externalNameCount: 0,
            platformNameCount: 0,
            caWithinModule: values.caWithinModule,
            unresolvedTypeRefs: values.unresolved,
            ambiguousTypeRefs: [],
            hasKnownAttachedMacro: false,
            cycle: values.cycle
        )
    }

    /// The type of `module` at `path` with `values`.
    static func type(_ module: String, _ path: String, _ values: Values) -> SyntaxTypeValues {
        type(identity(module, path), values)
    }

    /// The type of `module` at `path` with the default values.
    static func type(_ module: String, _ path: String) -> SyntaxTypeValues {
        type(identity(module, path), Values())
    }

    /// A `body` edge from `source` to `target`, with one reference.
    static func edge(_ source: SyntaxTypeIdentity, _ target: SyntaxTypeIdentity) -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: source,
            target: target,
            kinds: [.body],
            targetClass: .concrete,
            weakOrUnowned: false,
            references: 1,
            aliasOnly: false,
            conditionalReferences: 0,
            file: nil,
            line: nil
        )
    }

    /// A stored block of `types`, no import pairs.
    static func stored(_ types: [SyntaxTypeValues]) -> StoredSyntaxCoupling {
        StoredSyntaxCoupling(
            types: types.sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) },
            edges: [],
            moduleEdges: [],
            unresolvedExtensions: []
        )
    }

    /// A scan's block of `types`, `edges` and `unresolved` extensions.
    static func report(
        _ types: [SyntaxTypeValues],
        edges: [SyntaxTypeEdge],
        unresolved: [SyntaxUnresolvedExtension]
    ) -> SyntaxCouplingReport {
        SyntaxCouplingReport(
            types: types,
            typeEdges: edges,
            typeCycles: [],
            moduleEdges: [],
            unresolvedExtensions: unresolved,
            crossCheck: .notCompared(.indexAbsent)
        )
    }
}
