//
//  CoverageProgramTests.swift
//  SwiftStatsCoreTests
//
//  A coverage run whose tests start a program of the package (M5): built
//  with coverage, it writes profiles of its own under the name pattern it
//  inherits. They aren't a test bundle's, so they neither fail the run
//  nor count, and a test process that crashed still fails it. The same
//  holds for a dynamic library the tests load, whose profile the test
//  process writes beside its bundle's.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Coverage runs whose tests start a program, or load a dynamic library.
@Suite("Programs the tests start")
struct CoverageProgramTests {
    /// The program's signature.
    private static let signature = "77"
    /// What the program ran: its own code, and a function of a module the
    /// test bundles link too.
    private static let ran = """
        Counters:
          /p/Sources/tool/main.swift:main:
            Function count: 1
          $s5Probe7onlyKitSiyF:
            Function count: 9
        """
    /// What a run's reason says of it.
    private static let note = "a program the tests started, or a dynamic library they loaded, wrote coverage of its "
        + "own, which isn't counted, so what only it ran reads as not run, or has no data"

    /// The recorded scenario, with the profiles a program wrote that the
    /// tests of each of `frameworks` started, in that order.
    private static func scenario(startedBy frameworks: [String]) throws -> FakeToolchain.Scenario {
        var scenario = try FakeToolchain.recorded()
        scenario.profiles += frameworks.enumerated().map { ("\($1)\(signature)_0.\(900 + $0).profraw", 1) }
        scenario.shows[signature] = ran
        scenario.raws[signature] = ran
        return scenario
    }

    @Test(
        "a program's profiles are left out of the run, which says so, however often and wherever it was started",
        arguments: [["XCTest"], ["Swift Testing"], ["XCTest", "XCTest", "XCTest"], ["XCTest", "Swift Testing"]]
    )
    func leftOut(frameworks: [String]) throws {
        try CoverageHarness.run(try Self.scenario(startedBy: frameworks)) { outcome in
            #expect(outcome.run.status.state == .ran)
            #expect(outcome.run.status.reason == "tests passed; " + Self.note)
            #expect(outcome.run.status.options.contains("tests: passed"))

            let profiles = try #require(outcome.run.profiles)
            #expect(profiles.counts.keys.sorted() == ["ProbeTests", "SwiftTestKitTests"])
            #expect(profiles.counts["ProbeTests"]?["$s5Probe7onlyKitSiyF"] == nil)
            #expect(profiles.counts["SwiftTestKitTests"]?["$s5Probe7onlyKitSiyF"] == 1)
            #expect(profiles.hasExtraProfiles == false)
            // What it ran is kept apart, for the note on each function.
            #expect(profiles.programCounts == ["/p/Sources/tool/main.swift:main": 1, "$s5Probe7onlyKitSiyF": 9])
            let exported = outcome.toolchain.calls(of: "llvm-profdata").filter { $0.hasSuffix("swiftstats.profdata") }
            #expect(exported.count == 1 && exported.allSatisfy { $0.contains("\(Self.signature)_0.") == false })
            let merged = outcome.build.appendingPathComponent("\(Self.signature).profdata")
            #expect(FileManager.default.fileExists(atPath: merged.path) == false)
        }
    }

    @Test("the profile a test process writes for a dynamic library, under its own process id, is left out too")
    func dynamicLibrary() throws {
        var scenario = try FakeToolchain.recorded()
        let tested = try #require(scenario.profiles.first { $0.name.hasPrefix("XCTest") }).name
        let process = try #require(tested.split(separator: ".").dropLast().last)
        scenario.profiles.append(("XCTest\(Self.signature)_0.\(process).profraw", 1))
        scenario.shows[Self.signature] = "Counters:\n  $s4Plug4pullyS2iF:\n    Function count: 1"
        scenario.raws[Self.signature] = scenario.shows[Self.signature]
        try CoverageHarness.run(scenario) { outcome in
            #expect(outcome.run.status.state == .ran)
            #expect(outcome.run.status.reason == "tests passed; " + Self.note)
            #expect(outcome.run.profiles?.counts.keys.sorted() == ["ProbeTests", "SwiftTestKitTests"])
            #expect(outcome.run.profiles?.programCounts == ["$s4Plug4pullyS2iF": 1])
        }
    }

    @Test("what several programs ran is kept together, each function at its largest count")
    func severalPrograms() throws {
        var scenario = try Self.scenario(startedBy: ["XCTest"])
        let other = "78"
        scenario.profiles.append(("XCTest\(other)_0.950.profraw", 1))
        scenario.shows[other] = "Counters:\n  $s5Probe7onlyKitSiyF:\n    Function count: 4\n  $s4Plug4pullyS2iF:\n"
            + "    Function count: 2"
        scenario.raws[other] = scenario.shows[other]
        try CoverageHarness.run(scenario) { outcome in
            #expect(outcome.run.profiles?.programCounts
                == ["/p/Sources/tool/main.swift:main": 1, "$s5Probe7onlyKitSiyF": 9, "$s4Plug4pullyS2iF": 2])
        }
    }

    @Test("a run without a program asks nothing more of llvm-profdata than each bundle's own counts")
    func ordinaryRun() throws {
        try CoverageHarness.run(try FakeToolchain.recorded()) { outcome in
            let shows = outcome.toolchain.calls(of: "llvm-profdata").filter { $0.hasPrefix("show") }
            #expect(shows.count == 2 && shows.allSatisfy { $0.hasSuffix(".profdata") })
            #expect(outcome.run.profiles?.programCounts.isEmpty == true)
        }
    }

    @Test("when the tests fail too, the reason says both")
    func failingTests() throws {
        var scenario = try Self.scenario(startedBy: ["XCTest"])
        scenario.testStatus = 1
        try CoverageHarness.run(scenario) { outcome in
            #expect(outcome.run.status.state == .ran)
            #expect(outcome.run.status.reason
                == "tests failing (swift test exited 1); coverage merged from the test processes' profiles; "
                + Self.note)
        }
    }

    @Test("a test process that crashed fails the run, named by its bundle, though a program wrote profiles")
    func crash() throws {
        var scenario = try Self.scenario(startedBy: CoverageProfile.frameworks)
        let kit = CoverageHarness.signature(of: "SwiftTestKitTests", in: try FakeToolchain.recorded())
        scenario.profiles.removeAll { $0.name.hasPrefix("Swift Testing\(kit)_") }
        #expect(try CoverageHarness.failure(scenario)
            == "the Swift Testing test process for SwiftTestKitTests wrote no profile (it crashed or was killed)")
    }

    @Test("when every process of a bundle crashed, the program's profiles aren't taken for the bundle's")
    func everyProcessCrashed() throws {
        var scenario = try Self.scenario(startedBy: CoverageProfile.frameworks)
        let kit = CoverageHarness.signature(of: "SwiftTestKitTests", in: try FakeToolchain.recorded())
        scenario.profiles.removeAll { $0.name.contains("\(kit)_") }
        #expect(try CoverageHarness.failure(scenario)
            == "the XCTest test process for SwiftTestKitTests wrote no profile (it crashed or was killed)")
    }

    @Test("empty profiles that no bundle's explain fail the run, since nothing says what wrote them")
    func emptyProfiles() throws {
        var scenario = try FakeToolchain.recorded()
        scenario.profiles.append(("XCTest\(Self.signature)_0.900.profraw", 0))
        #expect(try CoverageHarness.failure(scenario)
            == "the XCTest test process with signature 77 wrote no profile (it crashed or was killed)")
    }

    @Test("a binary is a test bundle's when it holds the runner or a function of a test module, run or not")
    func testBundles() {
        let holds = { (functions: [String]) in
            CoverageBundles.isTestBundle(holding: functions, bundles: ["CoreTests", "my-tests"])
        }
        #expect(holds(["main", "$s9CoreTests28__SwiftPMGeneratedTestRunnerV4mainyyYaFZ"]))
        #expect(holds(["$s24SwiftInferTemplatesTests02__A21PMGeneratedTestRunnerV4mainyyYaFZ"]))
        #expect(holds(["$s4Core3addyS2i_SitF", "$s9CoreTests1TC8testToolyyKF"]))
        #expect(holds(["_$s8my_tests1fyyF"]))
        #expect(holds(["main", "$s4Core3addyS2i_SitF", "$s13CoreTestsKits1fyyF"]) == false)
        #expect(holds([]) == false)
    }
}
