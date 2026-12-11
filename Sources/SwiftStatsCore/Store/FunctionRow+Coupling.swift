//
//  FunctionRow+Coupling.swift
//  SwiftStatsCore
//
//  The 25 `function` columns store v7 adds (M7b, design §2.1, §7.1, §7.5):
//  a record's SwiftCodeMetrics coupling, flattened. The group comes back
//  only when `couplingStatus` holds a value, as the v3 groups' leading
//  columns decide theirs; within it, fan-out (the five counts and the
//  eight receivers), the parameter kinds and the shared state (the five
//  counts and their names, a JSON object of five sorted lists) are each
//  null or whole. They are null on rows written before v7 and on records
//  with no SwiftCodeMetrics record: never 0 for what wasn't computed. A
//  column that doesn't read, a group partly null or a count that isn't its
//  list's length throws `StoreError.damagedCoupling`, never a decoding
//  error.
//

extension FunctionRow {
    /// The columns of a whole group read back, by column.
    private typealias Counts = [CouplingColumns: Int]

    /// The v7 columns, as a second container beside `CodingKeys`.
    enum CouplingColumns: String, CodingKey, CaseIterable {
        case closureParameters, commonCouplingNames, couplingStatus, defaultedParameters, distinctBaseNames
        case escapingClosureParameters, fanOut, fanOutChained, fanOutImplicitMember, globalRefs, inoutParameters
        case macroExpansions, mutableGlobalRefs, mutableStaticRefs, receiverChain, receiverFree, receiverImplicit
        case receiverImplicitMember, receiverSelf, receiverSuper, receiverType, receiverUnknown, singletonRefs
        case staticRefs, variadicParameters
    }

    /// The fan-out columns.
    private static let fanOutColumns: [CouplingColumns] = [
        .fanOut, .fanOutImplicitMember, .fanOutChained, .distinctBaseNames, .macroExpansions, .receiverSelf,
        .receiverSuper, .receiverType, .receiverFree, .receiverImplicit, .receiverImplicitMember, .receiverChain,
        .receiverUnknown
    ]
    /// The parameter-kind columns.
    private static let parameterColumns: [CouplingColumns] = [
        .defaultedParameters, .variadicParameters, .inoutParameters, .closureParameters, .escapingClosureParameters
    ]
    /// The shared-state counts.
    private static let commonColumns: [CouplingColumns] = [
        .globalRefs, .mutableGlobalRefs, .staticRefs, .mutableStaticRefs, .singletonRefs
    ]

    /// The coupling the v7 columns `decoder` reads hold, for the row of
    /// snapshot `snapshotId`; nil when `couplingStatus` is null.
    static func coupling(from decoder: any Decoder, snapshotId: Int64) throws -> FunctionCoupling? {
        let damaged = { (reason: String) in StoreError.damagedCoupling(snapshot: snapshotId, reason: reason) }
        do {
            let container = try decoder.container(keyedBy: CouplingColumns.self)
            guard let status = try container.decodeIfPresent(String.self, forKey: .couplingStatus) else {
                return nil
            }
            guard let known = FunctionCoupling.Status(rawValue: status) else {
                throw damaged("couplingStatus `\(status)`")
            }
            return FunctionCoupling(
                status: known,
                fanOut: try group(fanOutColumns, in: container, damaged: damaged).map(fanOut),
                parameters: try group(parameterColumns, in: container, damaged: damaged).map(parameters),
                common: try common(in: container, damaged: damaged)
            )
        } catch let error as StoreError {
            throw error
        } catch {
            throw damaged("a coupling column doesn't read: \(error)")
        }
    }

    /// The counts of `columns` in `container`: nil when all are null, all
    /// of them when none is; a group partly null is damaged.
    private static func group(
        _ columns: [CouplingColumns],
        in container: KeyedDecodingContainer<CouplingColumns>,
        damaged: (String) -> StoreError
    ) throws -> Counts? {
        var counts: Counts = [:]
        for column in columns {
            counts[column] = try container.decodeIfPresent(Int.self, forKey: column)
        }
        if counts.isEmpty {
            return nil
        }
        guard counts.count == columns.count else {
            throw damaged("the group of \(columns[0].rawValue) is partly null")
        }
        return counts
    }

    /// The fan-out `counts` hold.
    private static func fanOut(_ counts: Counts) -> FunctionCoupling.FanOut {
        FunctionCoupling.FanOut(
            headline: counts[.fanOut] ?? 0,
            implicitMember: counts[.fanOutImplicitMember] ?? 0,
            chained: counts[.fanOutChained] ?? 0,
            distinctBaseNames: counts[.distinctBaseNames] ?? 0,
            macroExpansions: counts[.macroExpansions] ?? 0,
            byReceiver: CallReceivers(
                onSelf: counts[.receiverSelf] ?? 0,
                onSuper: counts[.receiverSuper] ?? 0,
                type: counts[.receiverType] ?? 0,
                free: counts[.receiverFree] ?? 0,
                implicit: counts[.receiverImplicit] ?? 0,
                implicitMember: counts[.receiverImplicitMember] ?? 0,
                chain: counts[.receiverChain] ?? 0,
                unknown: counts[.receiverUnknown] ?? 0
            )
        )
    }

    /// The parameter kinds `counts` hold.
    private static func parameters(_ counts: Counts) -> ParameterKinds {
        ParameterKinds(
            defaulted: counts[.defaultedParameters] ?? 0,
            variadic: counts[.variadicParameters] ?? 0,
            inOut: counts[.inoutParameters] ?? 0,
            closure: counts[.closureParameters] ?? 0,
            escapingClosure: counts[.escapingClosureParameters] ?? 0
        )
    }

    /// The shared state in `container`: nil when its counts and names are
    /// all null; partly null, names that don't read or a count that isn't
    /// its list's length is damaged.
    private static func common(
        in container: KeyedDecodingContainer<CouplingColumns>,
        damaged: (String) -> StoreError
    ) throws -> FunctionCoupling.Common? {
        let counts = try group(commonColumns, in: container, damaged: damaged)
        let text = try container.decodeIfPresent(String.self, forKey: .commonCouplingNames)
        guard let counts, let text else {
            if counts == nil, text == nil {
                return nil
            }
            throw damaged("the shared-state columns are partly null")
        }
        guard let common = try? RowJSON.decoded(FunctionCoupling.Common.self, from: text) else {
            throw damaged("commonCouplingNames `\(text)` doesn't read")
        }
        let lengths: Counts = [
            .globalRefs: common.globalRefs, .mutableGlobalRefs: common.mutableGlobalRefs,
            .staticRefs: common.staticRefs, .mutableStaticRefs: common.mutableStaticRefs,
            .singletonRefs: common.singletonRefs
        ]
        guard lengths == counts else {
            throw damaged("a shared-state count isn't its list's length")
        }
        return common
    }

    /// Writes the v7 columns of `coupling` to `encoder`, all null when it
    /// is nil, and a group's when it is.
    func encodeCoupling(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CouplingColumns.self)
        try container.encodeIfPresent(coupling?.status.rawValue, forKey: .couplingStatus)
        let fanOut = coupling?.fanOut
        let receivers = fanOut?.byReceiver
        let parameters = coupling?.parameters
        let common = coupling?.common
        let values: [(CouplingColumns, Int?)] = [
            (.fanOut, fanOut?.headline), (.fanOutImplicitMember, fanOut?.implicitMember),
            (.fanOutChained, fanOut?.chained), (.distinctBaseNames, fanOut?.distinctBaseNames),
            (.macroExpansions, fanOut?.macroExpansions), (.receiverSelf, receivers?.onSelf),
            (.receiverSuper, receivers?.onSuper), (.receiverType, receivers?.type), (.receiverFree, receivers?.free),
            (.receiverImplicit, receivers?.implicit), (.receiverImplicitMember, receivers?.implicitMember),
            (.receiverChain, receivers?.chain), (.receiverUnknown, receivers?.unknown),
            (.defaultedParameters, parameters?.defaulted), (.variadicParameters, parameters?.variadic),
            (.inoutParameters, parameters?.inOut), (.closureParameters, parameters?.closure),
            (.escapingClosureParameters, parameters?.escapingClosure), (.globalRefs, common?.globalRefs),
            (.mutableGlobalRefs, common?.mutableGlobalRefs), (.staticRefs, common?.staticRefs),
            (.mutableStaticRefs, common?.mutableStaticRefs), (.singletonRefs, common?.singletonRefs)
        ]
        for (column, value) in values {
            try container.encodeIfPresent(value, forKey: column)
        }
        try container.encodeIfPresent(common.map { RowJSON.text($0) }, forKey: .commonCouplingNames)
    }
}
