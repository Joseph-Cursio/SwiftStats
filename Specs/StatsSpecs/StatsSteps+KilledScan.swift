import Gherkin
@testable import SwiftStatsCore

/// What a scan does about a process an earlier one left running (PRD §7.7,
/// §7.8 and §7.9).
extension StatsSteps {
    /// Defines the steps about killed scans.
    static func defineKilledScanSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("a scan --{word} that was killed while its build ran") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context), reaching: .build), at: \.firstScan)
            try world.require(world.firstScan).killScan()
        }
        try registry.define("a scan --{word} that was killed while its tests ran") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context), reaching: .tests), at: \.firstScan)
            try world.require(world.firstScan).killScan()
        }
        try registry.define("a scan --{word} that Ctrl-C stopped while its build ran") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context), reaching: .build), at: \.firstScan)
            try world.require(world.firstScan).interruptScan()
        }
        try registry.define("a scan --{word} whose build is still running") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context), reaching: .build), at: \.firstScan)
        }
        try registry.define("a scan --{word} whose tests are still running") { world, context in
            try world.keep(try KilledScanStory(scanningWith: text(context), reaching: .tests), at: \.firstScan)
        }
        try defineLeftoverSteps(in: &registry)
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
        try registry.define("that step runs a build of its own, once the compile job has ended") { world, _ in
            switch try world.require(world.secondScan) {
            case .built(let besideLeftover):
                try expect(besideLeftover == false, "It runs a build beside the compile job.")

            case .failed(let found):
                throw StepFailure("It fails, since \"\(found)\".")
            }
        }
        try registry.define("that step runs a build of its own") { world, _ in
            if case .failed(let found) = try world.require(world.secondScan) {
                throw StepFailure("It fails, since \"\(found)\".")
            }
        }
    }

    /// Defines the steps about what the first scan's command left running.
    private static func defineLeftoverSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("that build has ended since") { world, _ in
            try world.require(world.firstScan).endBuild()
        }
        try registry.define("its swift test was killed too, which left a test process running") { world, _ in
            try world.require(world.firstScan).endBuild()
            try world.firstScan?.leave("swiftpm-testing-helper", endingAfter: nil)
        }
        try registry.define("its SwiftMutator was killed too, which left a test process running") { world, _ in
            try world.require(world.firstScan).endBuild()
            try world.firstScan?.leave("package_mutated.swiftpm-testing-helper", endingAfter: nil)
        }
        try registry.define(
            "its SwiftMutator was killed, which ended the scan but left a test process running"
        ) { world, _ in
            _ = try world.require(world.firstScan)
            try world.firstScan?.leave("package_mutated.swiftpm-testing-helper", endingAfter: nil)
            try world.require(world.firstScan).endBuild()
            try world.require(world.firstScan).waitForScan()
        }
        try registry.define("a compile job of that build is still running") { world, _ in
            _ = try world.require(world.firstScan)
            try world.firstScan?.leave("swift-frontend", endingAfter: nil)
        }
        try registry.define("a compile job of that build ends a second after the next scan reaches it") { world, _ in
            _ = try world.require(world.firstScan)
            try world.firstScan?.leave("swift-frontend", endingAfter: 1)
        }
    }
}
