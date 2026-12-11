//
//  SyntaxCouplingBuilder+Values.swift
//  SwiftStatsCore
//
//  A stored type's values (M7b, design §2.3), as SwiftCodeMetrics gives
//  them: the kind and the null reason mapped by raw value, the unresolved
//  and ambiguous names sorted by `NFC.precedes` (code point order breaking
//  a tie), and where to look, the primary record's start or, for a group,
//  its first extension fact by file in code point order, then offset.
//  Each raw value no case here names warns: a type of an unknown kind isn't
//  stored, an unknown null reason is stored as null (design §1.5). The
//  mappers take raw strings, so a test can drive them with a value no
//  SwiftCodeMetrics case has.
//

import SwiftCodeMetrics

extension SyntaxCouplingBuilder {
    /// How the warning for a raw value no case here names begins.
    static let unknownPrefix = "unknown SwiftCodeMetrics "

    /// The values of the type `stored`, read through `context`, and the
    /// warnings its raw values give; no values when its kind is unknown.
    static func typeValues(
        of stored: SyntaxTypeIdentities.Stored,
        in context: Context
    ) -> (values: SyntaxTypeValues?, problems: [FunctionCouplingMapper.Problem]) {
        let entry = context.joined.entries[stored.entry]
        let identity = stored.identity
        let result = context.syntax.modules[entry.module].analysis.types[entry.result]
        guard let kind = kind(result.kind.rawValue) else {
            return (nil, [unknown("type kind", result.kind.rawValue)])
        }
        let reason = result.cohesion.nullReason.map(\.rawValue)
        let nullReason = reason.flatMap(self.nullReason)
        let problems = reason.map { nullReason == nil ? [unknown("null reason", $0)] : [] } ?? []
        let place = location(of: entry, joined: context.joined)
        let values = SyntaxTypeValues(
            module: identity.module,
            typePath: identity.typePath,
            typeFile: identity.typeFile,
            kindClass: identity.kindClass,
            localTo: identity.localTo,
            kind: kind,
            isTest: context.syntax.modules[entry.module].isTest,
            file: place.file,
            line: place.line,
            nom: result.sizes.nom,
            instanceMembers: result.sizes.instanceMembers,
            staticMembers: result.sizes.staticMembers,
            initialisers: result.sizes.initialisers,
            computedProperties: result.sizes.computedProperties,
            subscripts: result.sizes.subscripts,
            noa: result.sizes.noa,
            caseCount: result.sizes.caseCount,
            wmcCognitive: result.wmc.cognitive,
            wmcDecisions: result.wmc.decisions,
            wmcIsDefaults: result.wmc.isDefaults,
            lcom4: result.cohesion.lcom4,
            lcom4NullReason: nullReason,
            ceTotal: result.coupling.ceTotal,
            ceConcrete: result.coupling.ceConcrete,
            ceProtocol: result.coupling.ceProtocol,
            ceView: result.coupling.ceView,
            ceNamespace: result.coupling.ceNamespace,
            ceFamily: result.coupling.ceFamily,
            internalRefs: result.coupling.internalRefs,
            externalNameCount: result.coupling.externalNameCount,
            platformNameCount: result.coupling.platformNameCount,
            caWithinModule: result.coupling.caWithinModule,
            unresolvedTypeRefs: FunctionCouplingMapper.sorted(result.unresolvedTypeRefs),
            ambiguousTypeRefs: FunctionCouplingMapper.sorted(result.ambiguousTypeRefs),
            hasKnownAttachedMacro: result.hasKnownAttachedMacro,
            cycle: nil
        )
        return (values, problems)
    }

    /// The kind SwiftCodeMetrics' raw type kind `raw` names; nil for a
    /// value no case here names.
    static func kind(_ raw: String) -> SyntaxTypeValues.Kind? {
        SyntaxTypeValues.Kind(rawValue: raw)
    }

    /// The reason SwiftCodeMetrics' raw null reason `raw` names; nil for a
    /// value no case here names.
    static func nullReason(_ raw: String) -> SyntaxTypeValues.NullReason? {
        SyntaxTypeValues.NullReason(rawValue: raw)
    }

    /// The warning for a raw value of SwiftCodeMetrics' `noun` that no case
    /// here names, on no file.
    static func unknown(_ noun: String, _ raw: String) -> FunctionCouplingMapper.Problem {
        FunctionCouplingMapper.Problem(file: "", line: 0, message: "\(unknownPrefix)\(noun) \"\(raw)\"")
    }

    /// Where to look for `entry`: its primary record's file and start line,
    /// or, for a group, its first fact's, by file in code point order, then
    /// offset.
    private static func location(
        of entry: SyntaxTypeJoin.Entry,
        joined: SyntaxTypeJoin.Joined
    ) -> (file: String, line: Int) {
        let placed = joined.placed
        if let primary = entry.records.first {
            let record = placed.types[primary]
            return (record.file, record.range.start.line)
        }
        let first = entry.facts.map { joined.facts[$0] }.min { lhs, rhs in
            if lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars) == false {
                return CodePointOrder.precedes(lhs.file, rhs.file)
            }
            return lhs.range.lowerBound < rhs.range.lowerBound
        }
        guard let first else {
            return ("", 0)
        }
        return (first.file, placed.offsets.line(of: first.range.lowerBound, in: first.file) ?? 0)
    }
}
