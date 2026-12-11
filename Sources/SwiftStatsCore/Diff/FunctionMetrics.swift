//
//  FunctionMetrics.swift
//  SwiftStatsCore
//
//  The metrics `diff` compares for a matched function record (PRD §6.6),
//  its coverage percentages among them when coverage compares (M5), its
//  mutation figures when SwiftMutator's results compare (M6), and its
//  SwiftCodeMetrics coupling counts (M7b, design §8.1): the fan-out
//  headline and side counts, distinct base names, macro expansions, the
//  five parameter kinds and the five shared-state counts, each present
//  when the row's coupling holds it. A coupling count with a value on one
//  side only isn't a delta (design §8.1), as a type's null isn't (§8.2):
//  a subscript gaining explicit accessors (`throughAccessors`) loses its
//  fan-out and shared-state groups, and a missing count is no reading to
//  compare. The other metrics keep their rule, a value on one side only
//  being a delta to or from null. The split by receiver isn't compared: it breaks down every
//  call site, so its parts sum to the three fan-out counts and add no
//  reading of their own.
//

/// Compares one matched pair of records.
enum FunctionMetrics {
    /// The changed metrics of `old` → `new`, with their finding `counts`,
    /// `coverage` and `mutation` figures, or nil when none changed; a
    /// coupling count only one of them holds is left out.
    static func delta(
        _ old: FunctionRow,
        _ new: FunctionRow,
        counts: FindingCounts,
        coverage: CoverageMetrics,
        mutation: MutationMetrics
    ) -> FunctionDelta? {
        let before = values(
            of: old,
            findings: counts.old[old.key] ?? [:],
            measured: (coverage.old[old.key] ?? [:]).merging(mutation.old[old.key] ?? [:]) { first, _ in first }
        )
        let after = values(
            of: new,
            findings: counts.new[new.key] ?? [:],
            measured: (coverage.new[new.key] ?? [:]).merging(mutation.new[new.key] ?? [:]) { first, _ in first }
        )
        let oneSided = Set(couplingValues(of: old.coupling).keys)
            .symmetricDifference(couplingValues(of: new.coupling).keys)
        let names = Set(before.keys).union(after.keys).subtracting(oneSided)
        let metrics = names.sorted().compactMap { name -> MetricDelta? in
            let previous = CountedMetrics.value(before[name], metric: name)
            let next = CountedMetrics.value(after[name], metric: name)
            return previous == next ? nil : MetricDelta(metric: name, before: previous, after: next)
        }
        return metrics.isEmpty ? nil : FunctionDelta(key: new.key, metrics: metrics)
    }

    /// Each metric of `row` that has a value, with its finding counts and
    /// the coverage and mutation figures `measured` for it.
    private static func values(
        of row: FunctionRow,
        findings: [String: Int],
        measured: [String: Double]
    ) -> [String: Double] {
        let optional: [String: Double?] = [
            "strippedLines": Double(row.strippedLines),
            "parameterCount": row.parameterCount.map(Double.init),
            "cognitive": row.cognitive.map(Double.init),
            "decisionCount": row.decisionCount.map(Double.init),
            "swiftLintCompatible": row.swiftLintCompatible.map(Double.init),
            "maxNesting": row.maxNesting.map(Double.init),
            "isAsync": row.isAsync ? 1 : 0
        ]
        var values = optional.compactMapValues(\.self)
        values.merge(couplingValues(of: row.coupling)) { first, _ in first }
        for (name, count) in findings {
            values[name] = Double(count)
        }
        values.merge(measured) { first, _ in first }
        return values
    }

    /// The coupling counts `coupling` holds, by metric name: each group's
    /// when it isn't null, none when the row has no coupling.
    static func couplingValues(of coupling: FunctionCoupling?) -> [String: Double] {
        var counts: [String: Int] = [:]
        if let fanOut = coupling?.fanOut {
            counts["fanOut"] = fanOut.headline
            counts["fanOutImplicitMember"] = fanOut.implicitMember
            counts["fanOutChained"] = fanOut.chained
            counts["distinctBaseNames"] = fanOut.distinctBaseNames
            counts["macroExpansions"] = fanOut.macroExpansions
        }
        if let parameters = coupling?.parameters {
            counts["defaultedParameters"] = parameters.defaulted
            counts["variadicParameters"] = parameters.variadic
            counts["inoutParameters"] = parameters.inOut
            counts["closureParameters"] = parameters.closure
            counts["escapingClosureParameters"] = parameters.escapingClosure
        }
        if let common = coupling?.common {
            counts["globalRefs"] = common.globalRefs
            counts["mutableGlobalRefs"] = common.mutableGlobalRefs
            counts["staticRefs"] = common.staticRefs
            counts["mutableStaticRefs"] = common.mutableStaticRefs
            counts["singletonRefs"] = common.singletonRefs
        }
        return counts.mapValues(Double.init)
    }
}
