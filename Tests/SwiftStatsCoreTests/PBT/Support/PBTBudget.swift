//
//  PBTBudget.swift
//  SwiftStatsCoreTests
//
//  How much each property test checks and how long it may take. Every
//  property draws `runs(base)` inputs, where `base` is its own count (the
//  engine's 100 unless a comment justifies another), and carries
//  `.timeLimit(PBTBudget.timeLimit)`. `propertyCheck` holds it to `limits`,
//  which count the check's own work; the time limit counts time on the
//  wall, the wait behind other tests included, and is there for a test that
//  hangs. `SWIFTSTATS_PBT_SCALE=<n>` multiplies every base count, so a long
//  run keeps the counts' proportions, and the limits on drawing and on time
//  grow with it so a long run doesn't time out on scale alone. The variable
//  changes how much is checked, never what a property means or which inputs
//  it can draw. These are its only readers.
//

import Foundation
import Testing

/// The run count and time limit every property test takes.
enum PBTBudget {
    /// The environment variable that multiplies every base count.
    static let scaleVariable = "SWIFTSTATS_PBT_SCALE"

    /// The inputs the engine draws for a check that gives no count.
    static let engineRuns = 100

    /// The largest scale read; a larger one reads as this. Assumed: no long
    /// run goes past ten thousand times the base counts (the design's
    /// longest is 100), and the bound keeps `runs(_:)` and the limits far from
    /// overflowing.
    static let maximumScale = 10_000

    /// This process's scale, read once from `SWIFTSTATS_PBT_SCALE`.
    static let scale = scale(from: ProcessInfo.processInfo.environment)

    /// The minutes on the wall a property test gets for each minute of work.
    /// A test's clock runs while others hold the cores, and a property that
    /// awaits a fixture's scan goes on only after the tests queued before it,
    /// up to a full run later (3.5 to 8 minutes on 8 cores in December 2026,
    /// the longest beside other builds). Assumed: no machine still in use
    /// gives a test less than a thirtieth of a core.
    static let wallMinutesPerMinute = 30

    /// The work after which a failing check stops looking for a smaller
    /// input, whatever the scale: a minute, all that a check in a plain run
    /// once had for drawing and shrinking together. A long run once gave
    /// more. Stopping here still gives the seed.
    static let shrinkingSeconds = 60

    /// The seconds of work a check may do per unit of scale.
    static let secondsPerUnit = 60

    /// How much work a check may do at this process's scale.
    static let limits = limits(scale: scale)

    /// The time limit of every property test at this process's scale.
    static let timeLimit = timeLimit(scale: scale)

    /// The scale `environment` sets: its `SWIFTSTATS_PBT_SCALE` as a whole
    /// number, at most `maximumScale`, including one too large for an `Int`;
    /// unset, not a number or below 1 reads as 1.
    static func scale(from environment: [String: String]) -> Int {
        guard let text = environment[scaleVariable] else {
            return 1
        }
        guard let value = Int(text) else {
            return isPositiveWholeNumber(text) ? maximumScale : 1
        }
        return value < 1 ? 1 : min(value, maximumScale)
    }

    /// Whether `text` is ASCII digits, optionally after a `+`, as `Int(_:)`
    /// reads a positive number: an unparsable one is then too large.
    private static func isPositiveWholeNumber(_ text: String) -> Bool {
        let digits = text.hasPrefix("+") ? text.dropFirst() : Substring(text)
        return digits.isEmpty == false && digits.allSatisfy { ("0"..."9").contains($0) }
    }

    /// The runs a property whose base count is `base` draws at this
    /// process's scale.
    static func runs(_ base: Int) -> Int {
        runs(base, scale: scale)
    }

    /// `base` times `scale`, or `Int.max` where the product would overflow.
    static func runs(_ base: Int, scale: Int) -> Int {
        let (product, overflow) = base.multipliedReportingOverflow(by: scale)
        return overflow ? Int.max : product
    }

    /// The limits at `scale`: a minute of work per unit of scale, and never
    /// less than a minute, to draw and check inputs, and `shrinkingSeconds`
    /// to shrink.
    static func limits(scale: Int) -> PropertyLimits {
        PropertyLimits(
            drawing: .seconds(secondsPerUnit * max(1, scale)),
            shrinking: .seconds(shrinkingSeconds)
        )
    }

    /// The time limit at `scale`: `wallMinutesPerMinute` for each minute of
    /// work `limits(scale:)` allows.
    static func timeLimit(scale: Int) -> TimeLimitTrait.Duration {
        .minutes(wallMinutesPerMinute * max(1, scale))
    }
}
