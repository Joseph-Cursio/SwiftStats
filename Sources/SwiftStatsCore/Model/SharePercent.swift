//
//  SharePercent.swift
//  SwiftStatsCore
//
//  A share of a count that is neither none nor all never reads as 0% or
//  100% (design B7, decided U14). Rounding would print 19,999 of 20,000
//  as 100 and 1 of 200,001 as 0, so the share is held one step inside:
//  at most 99.99 and at least 0.01 to two decimal places, 99.9 and 0.1 to
//  one. A fraction of a count is held the same way at its own precision:
//  at most 0.9999 and at least 0.0001 to four places. The value itself is
//  held, not just its printing, so the JSON, the store and Markdown
//  agree. All is still 100 (or 1) and none still 0. Limits never compare
//  against it: they compare the counts exactly (`PercentLimit`,
//  `MutationPool`).
//

/// Holds a share of a count off none and all.
enum SharePercent {
    /// Percentages are out of this.
    private static let wholePercent = 100.0

    /// `percent`, `part`'s share of `whole` as a percentage, rounded or
    /// about to be rounded to `steps` per percent (100 for two decimal
    /// places), held to one step above 0 and one below 100 when `part` is
    /// more than none and less than `whole`; as given otherwise. Holding
    /// before rounding gives what rounding first would.
    static func held(_ percent: Double, part: Int, whole: Int, steps: Double) -> Double {
        held(percent, part: part, whole: whole, steps: steps, outOf: wholePercent)
    }

    /// `share`, `part`'s share of `whole` out of `unit` (100 for a
    /// percentage, 1 for a fraction), rounded or about to be rounded to
    /// `steps` per one, held to one step above 0 and one below `unit`
    /// when `part` is more than none and less than `whole`; as given
    /// otherwise. Each bound is one correctly rounded division, so it
    /// equals the value rounding gives (0.01, 99.99, 0.0001, 0.9999).
    static func held(_ share: Double, part: Int, whole: Int, steps: Double, outOf unit: Double) -> Double {
        guard part > 0, part < whole else {
            return share
        }
        let least = 1 / steps
        let most = (unit * steps - 1) / steps
        return min(max(share, least), most)
    }
}
