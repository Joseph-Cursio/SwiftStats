//
//  FunctionCouplingMapper.swift
//  SwiftStatsCore
//
//  Gives each record its coupling values (M7b, design §2.1–§2.2) from the
//  SwiftCodeMetrics module-pass record the position join gave it. The
//  status maps by its raw value: `computed` and `not_applicable_kind` are
//  stored; `needs_module_pass` after the module pass, or a value no
//  SwiftCodeMetrics release this one knows has, leaves the record without
//  coupling and warns. Fan-out's receiver dictionary becomes eight named
//  counts, a missing kind 0 (SwiftCodeMetrics omits zero counts), so no
//  dictionary order reaches the JSON. The shared-state lists are sorted by
//  `NFC.precedes`. An accessor's parameters are its subscript's, so they
//  are left off the accessor; a subscript with explicit accessors, which
//  SwiftCodeMetrics doesn't record, takes them from its first accessor in
//  source order that carries them, as `throughAccessors`, and leaves the
//  fan-out and the shared state to the accessors (SwiftCodeMetrics puts a
//  subscript's parameters on its first accessor with a body,
//  `AccessorOwner.swift`; Spec §8.3). Every mapping reads raw strings, so a
//  new SwiftCodeMetrics case shows up as a warning instead of trapping.
//  The file imports SwiftCodeMetrics, so it never spells the four names
//  both modules declare (design §1.5): records are reached through the
//  join's result and SwiftCodeMetrics' records through the walk.
//

import SwiftCodeMetrics

/// Maps SwiftCodeMetrics' coupling values onto SwiftStats' records.
enum FunctionCouplingMapper {
    /// What one SwiftCodeMetrics record's values map to.
    enum Mapping: Hashable, Sendable {
        /// Values to store, and the receiver kinds no case here names,
        /// left out of the counts.
        case coupling(FunctionCoupling, unknownReceivers: [String])
        /// The record is still at `needs_module_pass`: no values.
        case needsModulePass
        /// A status no case here names, as SwiftCodeMetrics spells it: no
        /// values.
        case unknownStatus(String)
    }

    /// What a raw status reads as.
    enum StatusReading: Hashable, Sendable {
        /// `needs_module_pass`, which the module pass replaces.
        case needsModulePass
        /// A status that is stored, as SwiftStats names it.
        case stored(FunctionCoupling.Status)
        /// A value no case here names.
        case unknown(String)
    }

    /// The SwiftCodeMetrics status every record joined by the module pass
    /// is given.
    static let computedStatus = "computed"
    /// The SwiftCodeMetrics status of a record whose kind has no coupling.
    static let notApplicableStatus = "not_applicable_kind"
    /// The SwiftCodeMetrics status of a record the module pass hasn't seen.
    static let needsModulePassStatus = "needs_module_pass"

    /// `joined`'s records given their coupling values from the
    /// SwiftCodeMetrics records in `syntax` they joined, with a warning for
    /// each status or receiver kind that can't be mapped, after the join's
    /// own warnings. A target whose module pass reordered its records
    /// gives none: its records are the file passes' (design §1.3).
    static func attach(to joined: SyntaxRecordJoin.Joined, syntax: PackageSyntax) -> SyntaxRecordJoin.Joined {
        var records = joined.records
        var problems: [Problem] = []
        for index in records.indices {
            guard let match = joined.matches[index], syntax.modules[match.module].hasCoupling else {
                continue
            }
            let function = syntax.modules[match.module].analysis.functions[match.record]
            let record = records[index]
            let mapping = map(
                status: function.couplingStatus.rawValue,
                fanOut: function.fanOut,
                parameters: function.parameters,
                common: function.commonCoupling
            )
            if case let .coupling(coupling, _) = mapping {
                // An accessor's parameters are its subscript's (design §2.2).
                records[index].coupling = record.kind == .accessor ? withoutParameters(coupling) : coupling
            }
            problems += messages(of: mapping, key: record.key).map { message in
                Problem(file: record.file, line: record.range.start.line, message: message)
            }
        }
        for (index, coupling) in placements(in: joined, syntax: syntax) {
            records[index].coupling = coupling
        }
        let warnings = problems.sorted(by: Problem.precedes).map { ScanWarning(file: $0.file, message: $0.message) }
        return SyntaxRecordJoin.Joined(records: records, matches: joined.matches, warnings: joined.warnings + warnings)
    }

    /// The values one SwiftCodeMetrics record's raw status, fan-out,
    /// parameters and shared state map to: fan-out only for a `computed`
    /// record, the parameters and the shared state whenever
    /// SwiftCodeMetrics gave them.
    static func map(
        status raw: String,
        fanOut: FanOut?,
        parameters: ParameterCounts?,
        common: CommonCoupling?
    ) -> Mapping {
        let status: FunctionCoupling.Status
        switch self.status(raw) {
        case let .stored(stored):
            status = stored
        case .needsModulePass:
            return .needsModulePass
        case let .unknown(unknown):
            return .unknownStatus(unknown)
        }
        let mapped = status == .computed ? fanOut.map(self.fanOut) : nil
        let coupling = FunctionCoupling(
            status: status,
            fanOut: mapped?.fanOut,
            parameters: parameters.map(self.parameters),
            common: common.map(self.common)
        )
        return .coupling(coupling, unknownReceivers: mapped?.unknown ?? [])
    }

    /// The warnings `mapping` gives for the record keyed `key`: one for a
    /// status left at `needs_module_pass` or unknown, which leaves the
    /// record without coupling, and one for each unknown receiver kind.
    static func messages(of mapping: Mapping, key: String) -> [String] {
        switch mapping {
        case let .coupling(_, unknownReceivers):
            unknownReceivers.map { "unknown SwiftCodeMetrics receiver kind \"\($0)\"" }
        case .needsModulePass:
            ["SwiftCodeMetrics left \(key) at needs_module_pass after the module pass"]
        case let .unknownStatus(raw):
            ["unknown SwiftCodeMetrics coupling status \"\(raw)\""]
        }
    }

    /// What SwiftCodeMetrics' raw status `raw` reads as.
    static func status(_ raw: String) -> StatusReading {
        switch raw {
        case computedStatus:
            .stored(.computed)
        case notApplicableStatus:
            .stored(.notApplicable)
        case needsModulePassStatus:
            .needsModulePass
        default:
            .unknown(raw)
        }
    }

    /// `fanOut` with its receiver counts named, and the receiver kinds no
    /// case here names.
    static func fanOut(_ fanOut: FanOut) -> (fanOut: FunctionCoupling.FanOut, unknown: [String]) {
        var counts: [String: Int] = [:]
        for (kind, count) in fanOut.byReceiver {
            counts[kind.rawValue] = count
        }
        let named = receivers(counts)
        let mapped = FunctionCoupling.FanOut(
            headline: fanOut.fanOut,
            implicitMember: fanOut.fanOutImplicitMember,
            chained: fanOut.fanOutChained,
            distinctBaseNames: fanOut.distinctBaseNames,
            macroExpansions: fanOut.macroExpansionCount,
            byReceiver: named.receivers
        )
        return (mapped, named.unknown)
    }

    /// The eight receiver counts of `counts`, keyed by SwiftCodeMetrics'
    /// raw receiver kinds, a missing kind 0; and the keys no case here
    /// names, in code point order.
    static func receivers(_ counts: [String: Int]) -> (receivers: CallReceivers, unknown: [String]) {
        var named: [String: Int] = [:]
        var unknown: [String] = []
        for (raw, count) in counts {
            switch raw {
            case "self", "super", "T", "free", "implicit", ".", "chain", "?":
                named[raw] = count
            default:
                unknown.append(raw)
            }
        }
        let receivers = CallReceivers(
            onSelf: named["self", default: 0],
            onSuper: named["super", default: 0],
            type: named["T", default: 0],
            free: named["free", default: 0],
            implicit: named["implicit", default: 0],
            implicitMember: named[".", default: 0],
            chain: named["chain", default: 0],
            unknown: named["?", default: 0]
        )
        return (receivers, unknown.sorted(by: CodePointOrder.precedes))
    }

    /// The five parameter kinds of `counts`; SwiftCodeMetrics' total isn't
    /// kept, since it equals SwiftStats' own `parameterCount` (design §2.2).
    static func parameters(_ counts: ParameterCounts) -> ParameterKinds {
        ParameterKinds(
            defaulted: counts.defaultedParameterCount,
            variadic: counts.variadicParameterCount,
            inOut: counts.inoutParameterCount,
            closure: counts.closureParameterCount,
            escapingClosure: counts.escapingClosureParameterCount
        )
    }

    /// `common`'s five lists, each sorted by `NFC.precedes`, code point
    /// order breaking a tie between canonically equal names.
    static func common(_ common: CommonCoupling) -> FunctionCoupling.Common {
        FunctionCoupling.Common(
            globals: sorted(common.globals),
            mutableGlobals: sorted(common.mutableGlobals),
            statics: sorted(common.statics),
            mutableStatics: sorted(common.mutableStatics),
            singletons: sorted(common.singletons)
        )
    }

    /// `names` sorted by `NFC.precedes`, code point order breaking a tie.
    static func sorted(_ names: [String]) -> [String] {
        names.sorted(by: textPrecedes)
    }

    /// `coupling` without its parameter kinds.
    static func withoutParameters(_ coupling: FunctionCoupling) -> FunctionCoupling {
        FunctionCoupling(status: coupling.status, fanOut: coupling.fanOut, parameters: nil, common: coupling.common)
    }
}
