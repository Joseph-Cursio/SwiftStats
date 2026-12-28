import Foundation
import Gherkin
@testable import SwiftStatsCore

/// The tests that failed while coverage was measured (PRD §7.8).
extension StatsSteps {
    /// The column of `Given the package's test targets:`.
    enum TestTargetColumn: String, CaseIterable {
        /// The target's name.
        case target
    }

    /// Defines the steps about failed tests.
    static func defineFailedTestSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the package's test targets:") { world, context in
            let table = try context.dataTable()
            _ = try columns(of: table, as: TestTargetColumn.self)
            try world.expectFirst(world.testTargets.isEmpty)
            world.testTargets = try includedRows(of: table).flatMap(\.self)
        }
        try registry.define("XCTest printed:") { world, context in
            try world.keep(try context.docString().content, at: \.xctestOutput)
        }
        try registry.define("Swift Testing recorded these events:") { world, context in
            try world.keep(try context.docString().content, at: \.swiftTestingEvents)
        }
        try registry.define("swift test exits with status {int}") { world, context in
            guard let status = Int32(try text(context)) else {
                throw StepFailure("\"\(context.step.text)\" needs an exit status.")
            }
            world.coverageReason = try world.failingReason(status: status)
        }
        try registry.define("the report says of the coverage run:") { world, context in
            let expected = try context.docString().content.split(separator: "\n").joined(separator: " ")
            try expectEqual(try world.require(world.coverageReason), expected, what: "The coverage run's note")
        }
    }
}

extension StatsWorld {
    /// What the report says of a coverage run of the scenario's test targets
    /// whose `swift test` exited with `status`.
    func failingReason(status: Int32) throws -> String {
        try expect(testTargets.isEmpty == false, "The scenario names no test targets.")
        let failed = FailedTests.read(
            events: swiftTestingEvents.map { Data($0.utf8) },
            output: Data((xctestOutput ?? "").utf8),
            bundles: testTargets
        )
        return CoverageAdapter.failingReason(status: status, failed: failed, hasExtraProfiles: false)
    }
}
