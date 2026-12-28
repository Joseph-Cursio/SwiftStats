//
//  RawCouplingCase.swift
//  SwiftStatsCoreTests
//
//  What SwiftCodeMetrics may give for one record (M7b, design §2.1), as
//  decisions: the raw status, and the fan-out, the parameter counts and the
//  five lists of shared state, each there or nil. No two numbers of one
//  value are the same, and each list holds a name of its own, so two
//  columns taken for each other show. Beside them stands a dictionary of
//  receiver counts by raw text, which can hold kinds SwiftCodeMetrics'
//  own dictionary, keyed by its enum, can't.
//
//  SwiftCodeMetrics' values have no public initialiser but the decoding
//  one, so `Base` decodes one of each with nothing in it, once a test, and
//  fills a copy for each draw. The file imports SwiftCodeMetrics, so it
//  spells none of the four names both modules declare.
//

import Foundation
import SwiftCodeMetrics
import Testing

/// SwiftCodeMetrics' raw values of one record, as decisions.
struct RawCouplingCase: Sendable, CustomTestStringConvertible {
    /// What a raw status is to the design's table.
    enum StatusGroup: Sendable, CaseIterable {
        /// `computed`.
        case computed
        /// `needs_module_pass`.
        case needsModulePass
        /// `not_applicable_kind`.
        case notApplicable
        /// Any other text.
        case unknown
    }

    /// Fan-out's five numbers, in the order of the design's table.
    struct Totals: Sendable {
        /// The headline.
        let headline: Int
        /// The implicit members.
        let implicitMember: Int
        /// The chained calls.
        let chained: Int
        /// The distinct base names.
        let baseNames: Int
        /// The macro expansions.
        let macros: Int
    }

    /// The six parameter counts, each its own number.
    struct Counts: Sendable {
        /// The total, then the five kinds in the order of the design's
        /// table.
        let numbers: [Int]
    }

    /// The five lists of shared state.
    struct Lists: Sendable {
        /// Each list's names, in the order of the design's table.
        let names: [[String]]
    }

    /// SwiftCodeMetrics' three values, as `map` takes them.
    struct Values: Sendable {
        /// The fan-out.
        let fanOut: FanOut?
        /// The parameter counts.
        let parameters: ParameterCounts?
        /// The shared state.
        let common: CommonCoupling?
    }

    /// One of each of SwiftCodeMetrics' values with nothing in it.
    struct Base: Sendable {
        /// The fan-out.
        private let fanOut: FanOut
        /// The parameter counts.
        private let parameters: ParameterCounts
        /// The shared state.
        private let common: CommonCoupling

        /// The values, decoded.
        init() throws {
            let decoder = JSONDecoder()
            fanOut = try decoder.decode(FanOut.self, from: Data(#"""
            {"fanOut": 0, "fanOutImplicitMember": 0, "fanOutChained": 0, "byReceiver": {},
            "distinctBaseNames": 0, "macroExpansionCount": 0, "calls": []}
            """#.utf8))
            parameters = try decoder.decode(ParameterCounts.self, from: Data(#"""
            {"parameterCount": 0, "defaultedParameterCount": 0, "variadicParameterCount": 0,
            "inoutParameterCount": 0, "closureParameterCount": 0, "escapingClosureParameterCount": 0}
            """#.utf8))
            common = try decoder.decode(CommonCoupling.self, from: Data(#"""
            {"globals": [], "mutableGlobals": [], "statics": [], "mutableStatics": [], "singletons": []}
            """#.utf8))
        }

        /// The values `drawn` decides.
        func filled(by drawn: RawCouplingCase) -> Values {
            Values(
                fanOut: drawn.totals.map { filled($0, receivers: drawn.receivers) },
                parameters: drawn.parameters.map(filled),
                common: drawn.lists.map(filled)
            )
        }

        /// The fan-out of `totals` and those of `receivers` whose kind
        /// SwiftCodeMetrics has.
        private func filled(_ totals: Totals, receivers: [Receiver]) -> FanOut {
            var filled = fanOut
            filled.fanOut = totals.headline
            filled.fanOutImplicitMember = totals.implicitMember
            filled.fanOutChained = totals.chained
            filled.distinctBaseNames = totals.baseNames
            filled.macroExpansionCount = totals.macros
            for receiver in receivers {
                if let kind = ReceiverKind(rawValue: receiver.kind) {
                    filled.byReceiver[kind] = receiver.count
                }
            }
            return filled
        }

        /// The parameter counts of `counts`.
        private func filled(_ counts: Counts) -> ParameterCounts {
            let places: [WritableKeyPath<ParameterCounts, Int>] = [
                \.parameterCount, \.defaultedParameterCount, \.variadicParameterCount,
                \.inoutParameterCount, \.closureParameterCount, \.escapingClosureParameterCount
            ]
            return zip(places, counts.numbers).reduce(into: parameters) { $0[keyPath: $1.0] = $1.1 }
        }

        /// The shared state of `lists`.
        private func filled(_ lists: Lists) -> CommonCoupling {
            let places: [WritableKeyPath<CommonCoupling, [String]>] = [
                \.globals, \.mutableGlobals, \.statics, \.mutableStatics, \.singletons
            ]
            return zip(places, lists.names).reduce(into: common) { $0[keyPath: $1.0] = $1.1 }
        }
    }

    /// A receiver kind and its count.
    struct Receiver: Sendable {
        /// The kind, by its raw text.
        let kind: String
        /// How many call keys have it.
        let count: Int
    }

    /// What the status is to the table.
    let group: StatusGroup
    /// The raw status.
    let status: String
    /// Fan-out's five numbers, nil when there is no fan-out.
    let totals: Totals?
    /// The six parameter counts, nil when there are none.
    let parameters: Counts?
    /// The five lists of names, nil when there is no shared state.
    let lists: Lists?
    /// The receiver kinds and their counts, unknown kinds included.
    let receivers: [Receiver]

    /// The receiver counts, by their kinds' raw text.
    var receiverCounts: [String: Int] {
        Dictionary(uniqueKeysWithValues: receivers.map { ($0.kind, $0.count) })
    }

    /// Whether the record keeps its parameters and its shared state.
    var isKept: Bool {
        group == .computed || group == .notApplicable
    }

    /// The case, in ASCII.
    var testDescription: String {
        let fanOut = totals.map { "\($0)" } ?? "none"
        let counts = parameters.map { "\($0.numbers)" } ?? "none"
        let shared = lists.map { "\($0.names)" } ?? "none"
        let kinds = receivers.map { "\($0.kind.debugDescription) \($0.count)" }.joined(separator: ", ")
        return PBTTrace.ascii(
            "status \(status.debugDescription); fan-out \(fanOut); parameters \(counts); names \(shared); "
                + "receivers \(kinds)"
        )
    }
}
