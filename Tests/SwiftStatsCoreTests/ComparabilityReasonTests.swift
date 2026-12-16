//
//  ComparabilityReasonTests.swift
//  SwiftStatsCoreTests
//
//  The reason given for a collector that needs another to compare, when
//  that one doesn't (PRD §6.6): those SwiftStats' own code reads or maps
//  need `swiftstats`, and the index and the dead code also need the T1
//  build. The reason is a build difference only when the builds differ,
//  and otherwise what kept the other's results from comparing. Saying
//  "build" for an option sends the reader looking for a rebuild when a
//  rescan with matching options is the fix.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Comparability reasons")
struct ComparabilityReasonTests {
    /// What SwiftStats' own code does with each collector it reads or maps.
    private static let ownWork = [
        "build": "maps the timings and warnings",
        "coverage": "maps the coverage",
        "dependencies": "reads the graph",
        "history": "reads the history",
        "index": "reads the index",
        "periphery": "maps the dead code",
        "swifteffectinference": "maps the side effects",
        "swiftmutator": "maps the mutants"
    ]

    /// A run of `name` with the fields comparability reads.
    private static func run(
        _ name: String,
        state: CollectorState = .ran,
        version: String? = "1",
        identity: String? = "inputs:aaa",
        options: [String] = []
    ) -> CollectorRunInfo {
        CollectorRunInfo(
            name: name,
            state: state,
            reason: state == .ran ? nil : "not found",
            version: version,
            identity: identity,
            identityLabel: nil,
            options: options,
            durationMilliseconds: 0
        )
    }

    /// Each collector's reason between a snapshot of default runs and one
    /// where `changed` replaces the run of its name.
    private static func reasons(_ changed: CollectorRunInfo) -> [String: String] {
        let runs = (["swiftstats", "swiftlint"] + ownWork.keys.sorted()).map { run($0) }
        let info = { (collectors: [CollectorRunInfo]) in
            SnapshotInfo(
                package: "P",
                git: .outsideGit,
                date: "d",
                toolchain: SnapshotHarness.toolchain,
                collectors: collectors
            )
        }
        let comparisons = Comparability.compare(info(runs), info(runs.map { $0.name == changed.name ? changed : $0 }))
        return Dictionary(uniqueKeysWithValues: comparisons.compactMap { comparison in
            comparison.reason.map { reason in (comparison.name, reason) }
        })
    }

    @Test("SwiftStats' builds differing is the reason only when they do")
    func differentBuilds() {
        let expected = Self.ownWork.mapValues { "SwiftStats' build differs, and its own code \($0)" }

        #expect(Self.reasons(Self.run("swiftstats", identity: "inputs:bbb"))
            == expected.merging(["swiftstats": "different builds"]) { $1 })
    }

    @Test(
        "with one SwiftStats build, the reason is what kept its own results from comparing",
        arguments: [
            (run("swiftstats", options: ["generated: **/*.generated.swift"]), "different options"),
            (run("swiftstats", version: "2"), "different versions"),
            (run("swiftstats", identity: nil), "a build identity is unknown"),
            (run("swiftstats", state: .failed), "failed in the newer snapshot: not found")
        ]
    )
    func sameBuild(own: CollectorRunInfo, cause: String) {
        let expected = Self.ownWork.mapValues { work in
            "SwiftStats' own results don't compare (\(cause)), and its own code \(work)"
        }

        #expect(Self.reasons(own) == expected.merging(["swiftstats": cause]) { $1 })
    }

    @Test("the index and the dead code say the T1 build differs when it does")
    func differentT1Builds() {
        let reason = "the build differs: the index and the dead code come from it"

        #expect(Self.reasons(Self.run("build", identity: "swift:other"))
            == ["build": "different builds", "index": reason, "periphery": reason])
    }

    @Test(
        """
        when the T1 builds aren't known to differ, the index and the dead code say what kept the build's results \
        from comparing
        """,
        arguments: [
            (run("build", options: [".swift-version: 6.4.1"]), "different options"),
            (run("build", version: "2"), "different versions"),
            (run("build", identity: nil), "a build identity is unknown"),
            (run("build", state: .skipped), "skipped in the newer snapshot: not found")
        ]
    )
    func sameT1Build(build: CollectorRunInfo, cause: String) {
        let reason = "the build's results don't compare (\(cause)): "
            + "the index and the dead code come from the same build"

        #expect(Self.reasons(build) == ["build": cause, "index": reason, "periphery": reason])
    }

    @Test("nothing has a reason when every run matches")
    func compared() {
        #expect(Self.reasons(Self.run("swiftstats")).isEmpty)
    }
}
