//
//  MarkerTally.swift
//  SwiftStatsCore
//
//  How risky + untested judged its markers (M5): tested, tested as far as
//  code counted with them says, untested, and with no coverage data
//  by reason, as its rule states them.
//

/// Risk markers judged, by verdict.
struct MarkerTally {
    /// Markers tested.
    var tested = 0
    /// Those of them that may not have run, though code counted with them did.
    var partlyRun = 0
    /// Markers untested.
    var untested = 0
    /// Markers with no coverage data, by reason.
    var noData: [String: Int] = [:]

    /// The counts as the rule states them.
    var text: String {
        let total = tested + untested + withoutData
        let why = reasons.isEmpty ? "" : " (" + reasons + ")"
        return "\(total) markers: \(tested) tested (\(partlyRun) unsure, counted with other code), "
            + "\(untested) untested, \(withoutData) with no coverage data\(why)"
    }

    /// Why no marker can be listed: there are some, and none has coverage
    /// data.
    var unjudged: String? {
        tested + untested == 0 && withoutData > 0
            ? "none of the crash and race markers (\(withoutData)) has coverage data: \(reasons)" : nil
    }

    /// The markers with no coverage data.
    private var withoutData: Int {
        noData.values.reduce(0, +)
    }

    /// Those by reason, in words.
    private var reasons: String {
        noData.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
    }

    /// Counts `verdict`.
    mutating func count(_ verdict: MarkerVerdict) {
        switch verdict {
        case .tested(let partly):
            tested += 1
            partlyRun += partly ? 1 : 0

        case .untested:
            untested += 1

        case .noData(let reason):
            noData[reason, default: 0] += 1
        }
    }
}
