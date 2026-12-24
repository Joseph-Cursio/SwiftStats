import Gherkin
@testable import SwiftStatsCore

/// What a scan does about a process an earlier one left running (PRD §7.7,
/// §7.8 and §7.9).
extension StatsSteps {
    /// Defines the steps about killed scans.
    static func defineKilledScanSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("a scan --{word} that was killed while its build ran") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context)), at: \.firstScan)
            try world.require(world.firstScan).killScan()
        }
        try registry.define("a scan --{word} whose build is still running") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context)), at: \.firstScan)
        }
        try registry.define("that build has ended since") { world, _ in
            try world.require(world.firstScan).endBuild()
        }
        try registry.define("SwiftStats scans the package again with --{word}") { world, context in
            world.secondScan = try world.require(world.firstScan).scanAgain(with: text(context))
        }
        try registry.define("that step fails, since {string}") { world, context in
            let reason = try text(context)
            switch try world.require(world.secondScan) {
            case .built:
                throw StepFailure("The step ran a build.")

            case .failed(let found):
                try expect(found == reason, "It fails, since \"\(found)\".")
            }
        }
        try registry.define("that step runs a build of its own") { world, _ in
            if case .failed(let found) = try world.require(world.secondScan) {
                throw StepFailure("It fails, since \"\(found)\".")
            }
        }
    }
}
