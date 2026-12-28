//
//  CouplingTableModel.swift
//  SwiftStatsCoreTests
//
//  What SwiftStats stores of one function's coupling, from SwiftCodeMetrics'
//  raw values: the table of the M7b design's section 2.1, a row at a time.
//  Written from sections 1.5 and 2.1 of that design, the settled readings
//  of its raw values and messages, and the signatures of the types. Its
//  author had not read `FunctionCouplingMapper`, SwiftCodeMetrics' sources
//  or any test of either.
//
//  Readings:
//  - Fan-out is kept for `computed` alone. A not-applicable record keeps
//    its parameter counts and its lists, as they are given.
//  - A receiver kind with no count is 0. An unknown kind is in no column
//    and gives one message, its count being 0 or not; the messages are in
//    the kinds' code point order.
//  - The status is read first: a record left at `needs_module_pass`, or one
//    with an unknown status, gives its one message and no coupling, so
//    nothing is said of its receivers.
//  - Open: the words call a list's names distinct and its count the list's
//    `count`, and don't say who makes them so. Here the list is kept as it
//    is given, sorted: a name given twice stays twice.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

/// The design's table from SwiftCodeMetrics' values to a function's coupling.
enum CouplingTableModel {
    /// What a joined record gives.
    struct Outcome {
        /// The coupling stored, nil when none is.
        let coupling: FunctionCoupling?
        /// The warnings, in order.
        let messages: [String]
    }

    /// The receiver kinds' columns, and what is said of the others.
    struct Receivers {
        /// The eight columns.
        let columns: CallReceivers
        /// One warning for each unknown kind.
        let messages: [String]
    }

    /// The raw receiver kinds the table has a column for.
    static let receiverKinds = ["self", "super", "T", "free", "implicit", ".", "chain", "?"]

    /// What the record of the function `key` gives, from its raw `status`
    /// and its three values.
    static func outcome(
        status: String,
        fanOut: FanOut?,
        parameters: ParameterCounts?,
        common: CommonCoupling?,
        key: String
    ) -> Outcome {
        switch status {
        case "computed":
            let counts = fanOut.map(Self.fanOut)
            let coupling = FunctionCoupling(
                status: .computed,
                fanOut: counts?.columns,
                parameters: parameters.map(Self.parameters),
                common: common.map(Self.common)
            )
            return Outcome(coupling: coupling, messages: counts?.messages ?? [])

        case "not_applicable_kind":
            let coupling = FunctionCoupling(
                status: .notApplicable,
                fanOut: nil,
                parameters: parameters.map(Self.parameters),
                common: common.map(Self.common)
            )
            return Outcome(coupling: coupling, messages: [])

        case "needs_module_pass":
            let message = "SwiftCodeMetrics left \(key) at needs_module_pass after the module pass"
            return Outcome(coupling: nil, messages: [message])

        default:
            return Outcome(coupling: nil, messages: ["unknown SwiftCodeMetrics coupling status \"\(status)\""])
        }
    }

    /// The receiver columns of `counts`, by the kinds' raw values.
    static func receivers(_ counts: [String: Int]) -> Receivers {
        let columns = CallReceivers(
            onSelf: counts["self"] ?? 0,
            onSuper: counts["super"] ?? 0,
            type: counts["T"] ?? 0,
            free: counts["free"] ?? 0,
            implicit: counts["implicit"] ?? 0,
            implicitMember: counts["."] ?? 0,
            chain: counts["chain"] ?? 0,
            unknown: counts["?"] ?? 0
        )
        let unknown = counts.keys.filter { receiverKinds.contains($0) == false }
        let ordered = unknown.sorted { first, second in
            ComparatorLawTests.TextOrder.codePoints.compare(scalars(first), scalars(second)) < 0
        }
        return Receivers(
            columns: columns,
            messages: ordered.map { "unknown SwiftCodeMetrics receiver kind \"\($0)\"" }
        )
    }

    /// The five parameter columns.
    static func parameters(_ counts: ParameterCounts) -> ParameterKinds {
        ParameterKinds(
            defaulted: counts.defaultedParameterCount,
            variadic: counts.variadicParameterCount,
            inOut: counts.inoutParameterCount,
            closure: counts.closureParameterCount,
            escapingClosure: counts.escapingClosureParameterCount
        )
    }

    /// The five lists of names, each sorted.
    static func common(_ lists: CommonCoupling) -> FunctionCoupling.Common {
        FunctionCoupling.Common(
            globals: sorted(lists.globals),
            mutableGlobals: sorted(lists.mutableGlobals),
            statics: sorted(lists.statics),
            mutableStatics: sorted(lists.mutableStatics),
            singletons: sorted(lists.singletons)
        )
    }

    /// `names` by their normalization form C, scalar by scalar, and two
    /// that are equal in it by their own scalars.
    static func sorted(_ names: [String]) -> [String] {
        names.sorted { first, second in
            ComparatorLawTests.TextOrder.normalFormThenCodePoints.compare(scalars(first), scalars(second)) < 0
        }
    }

    /// The Unicode scalars of `text`.
    static func scalars(_ text: String) -> [Unicode.Scalar] {
        Array(text.unicodeScalars)
    }

    /// The five lists of `common`, in the table's order, as scalars, which
    /// tell apart two names `String`'s `==` takes for one.
    static func spelled(_ common: FunctionCoupling.Common) -> [[[Unicode.Scalar]]] {
        [common.globals, common.mutableGlobals, common.statics, common.mutableStatics, common.singletons]
            .map { $0.map(scalars) }
    }

    /// Whether two couplings are the same, their names scalar by scalar.
    static func isSame(_ first: FunctionCoupling?, _ second: FunctionCoupling?) -> Bool {
        first?.status == second?.status
            && first?.fanOut == second?.fanOut
            && first?.parameters == second?.parameters
            && first?.common.map(spelled) == second?.common.map(spelled)
    }

    /// Whether two lists of messages are the same, scalar by scalar.
    static func isSame(_ first: [String], _ second: [String]) -> Bool {
        first.map(scalars) == second.map(scalars)
    }

    /// The fan-out columns, and what is said of an unknown receiver kind.
    private static func fanOut(_ raw: FanOut) -> (columns: FunctionCoupling.FanOut, messages: [String]) {
        let byKind = Dictionary(uniqueKeysWithValues: raw.byReceiver.map { ($0.key.rawValue, $0.value) })
        let found = receivers(byKind)
        let columns = FunctionCoupling.FanOut(
            headline: raw.fanOut,
            implicitMember: raw.fanOutImplicitMember,
            chained: raw.fanOutChained,
            distinctBaseNames: raw.distinctBaseNames,
            macroExpansions: raw.macroExpansionCount,
            byReceiver: found.columns
        )
        return (columns, found.messages)
    }
}
