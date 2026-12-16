//
//  ComparabilityReasonTests.swift
//  SwiftStatsCoreTests
//
//  The reason given for a collector SwiftStats' own code reads or maps
//  when `swiftstats` doesn't compare (PRD §6.6): a build difference only
//  when SwiftStats' builds differ, and otherwise what kept its own results
//  from comparing. Saying "build" for an option sends the reader looking
//  for a rebuild when a rescan with matching options is the fix.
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

    /// Each collector's reason between a snapshot whose `swiftstats` run is
    /// the default one and a snapshot where it is `own`. Every other
    /// collector runs alike in both.
    private static func reasons(_ own: CollectorRunInfo) -> [String: String] {
        let info = { (swiftstats: CollectorRunInfo) in
            SnapshotInfo(
                package: "P",
                git: .outsideGit,
                date: "d",
                toolchain: SnapshotHarness.toolchain,
                collectors: [swiftstats, run("swiftlint")] + ownWork.keys.sorted().map { run($0) }
            )
        }
        let comparisons = Comparability.compare(info(run("swiftstats")), info(own))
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

    @Test("nothing has a reason when SwiftStats' own results compare")
    func compared() {
        #expect(Self.reasons(Self.run("swiftstats")).isEmpty)
    }
}
