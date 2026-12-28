//
//  CoverageFailedTestsTests.swift
//  SwiftStatsCoreTests
//
//  The failed tests a whole coverage run names in its reason (M5), against
//  a fake toolchain whose `swift test` prints XCTest's lines and writes
//  Swift Testing's events.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Coverage runs whose tests fail, and what they say of them.
@Suite("Failed tests of a coverage run")
struct CoverageFailedTestsTests {
    @Test("the reason names the failed tests of both frameworks, and never one an earlier run's events named")
    func failedTestNames() throws {
        var scenario = try FakeToolchain.recorded()
        scenario.testStatus = 1
        scenario.testScript = #"""
            [ -e "$scratch/swiftstats-events.jsonl" ] && exit 98
            echo "Test Case '-[ProbeTests.Counting testAdd]' started."
            echo "Test Case '-[ProbeTests.Counting testAdd]' failed (0.004 seconds)."
            cat > "$scratch/swiftstats-events.jsonl" <<'EVENTS'
            {"kind":"event","payload":{"kind":"runEnded","messages":[]}}
            {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],\#
            "testID":"SwiftTestKitTests.adds()/Kit.swift:5:2"}}
            {"kind":"event","payload":{"kind":"runEnded","messages":[]}}
            EVENTS

            """#
        let plant = { (root: URL) in
            let build = root.appendingPathComponent(".swiftstats/coverage-build")
            try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: build.appendingPathComponent("swiftstats-events.jsonl"))
        }
        try CoverageHarness.run(scenario, arguments: [], prepare: plant) { outcome in
            #expect(outcome.run.status.reason == """
                tests failing (swift test exited 1): `ProbeTests.Counting/testAdd`, `SwiftTestKitTests.adds()`; \
                coverage merged from the test processes' profiles
                """)
        }

        scenario.testStatus = 0
        try CoverageHarness.run(scenario) { outcome in
            #expect(outcome.run.status.state == .ran && outcome.run.status.reason == nil)
        }
    }
}
