//
//  SyntaxPathsPBT+ReductionExamples.swift
//  SwiftStatsCoreTests
//
//  The named examples of `reducedWalkIsTheWholeWalk` (M7b PBT round 2,
//  R2.5), each passing both paths' outcomes to the property's shared
//  check: the two packages `SyntaxReductionTests` reduces, the Coupling
//  fixture, its records handed over in reverse, and targets `Alpha` and
//  `Beta` with records of a target no walk knows (`Ghost`) and of a file
//  no walk reads (`Alpha/Z.swift`) among them; and a clash, `Beta`
//  described with `Alpha`'s C99 name, where both targets extend `Array`
//  and the second group isn't stored. The `Ghost` inputs
//  (`ghostAndStrayInputs`) also feed the planted defect meta-test in
//  `+Defects`.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// The reduction inputs of a harness's package: every target walked,
    /// its measured records cleared, then as `records` gives them.
    static func reductionInputs(
        of harness: SyntaxCouplingHarness,
        records: ([FunctionRecord]) -> [FunctionRecord]
    ) -> ReductionInputs {
        let measured = harness.measured.records.map { record in
            var cleared = record
            cleared.complexity = nil
            cleared.coupling = nil
            return cleared
        }
        return ReductionInputs(
            targets: Array(zip(harness.inputs.targets, harness.inputs.parsedByTarget)),
            names: harness.inputs.names,
            records: records(measured),
            collected: harness.collected
        )
    }

    /// The inputs of `SyntaxReductionTests.mergedEqualsOneJoin`: targets
    /// `Alpha` and `Beta` walked, `two()` and `three()` left out of the
    /// records, and among them a record of a target no walk knows
    /// (`Ghost`) and one of a file no walk reads (`Alpha/Z.swift`).
    static func ghostAndStrayInputs() throws -> ReductionInputs {
        let alpha = "func one() -> Int {\n    1\n}\n\nfunc two() {}\n\n"
            + "struct Box {}\n\nstruct Crate {\n    let box: Box\n}\n"
        let harness = try SyntaxCouplingHarness.targets([
            "Alpha": [(name: "A.swift", source: alpha)],
            "Beta": [(name: "B.swift", source: "func three() {}\n\nfunc four() {}\n")]
        ])
        let ghost = try SyntaxCouplingHarness.targets(["Ghost": [(name: "G.swift", source: "func ghost() {}\n")]])
            .measured.records
        let stray = try SyntaxCouplingHarness.targets(["Alpha": [(name: "Z.swift", source: "func stray() {}\n")]])
            .measured.records
        return Self.reductionInputs(of: harness) { measured in
            let kept = measured.filter { record in
                record.key.hasSuffix("two()") == false && record.key.hasSuffix("three()") == false
            }
            return Array(kept.prefix(1)) + ghost + Array(kept.dropFirst()) + stray
        }
    }

    @Test("the Coupling fixture, its records handed over in reverse, reduces to one join and one build")
    func couplingFixtureReducesAsTheWholeWalk() throws {
        let inputs = Self.reductionInputs(of: try SyntaxCouplingHarness.coupling()) { $0.reversed() }
        let reduced = Self.reducedWalk(inputs)
        let whole = Self.wholeWalk(inputs)

        #expect(Self.checkReduction(reduced, against: whole))
        #expect(inputs.targets.count == 7)
        #expect(whole.coupling.report.typeEdges.isEmpty == false)
        #expect(whole.coupling.report.typeCycles.isEmpty == false)
        #expect(Set(whole.joined.matches.compactMap { $0?.module }).count > 1)
    }

    @Test("records of no walked target and of no walked file reduce to one join's, warnings in its order")
    func ghostAndStrayRecordsReduceAsOneJoin() throws {
        let inputs = try Self.ghostAndStrayInputs()
        let whole = Self.wholeWalk(inputs)

        #expect(Self.checkReduction(Self.reducedWalk(inputs), against: whole))
        #expect(whole.joined.warnings.map(\.message) == [
            "no complexity score for Ghost::func ghost()",
            "no complexity score for Alpha::func stray()",
            "complexity of two() at line 5 (inside a macro's arguments?) joins no record",
            "complexity of three() at line 1 (inside a macro's arguments?) joins no record"
        ])
        #expect(whole.joined.matches.map { $0?.module } == [0, nil, 1, nil])
    }

    @Test("two targets of one C99 name both extending Array store the group once, as one build does")
    func clashStoresASharedGroupOnce() {
        let alpha = "struct A1 {}\n" + Self.clashExtension
        let beta = "struct B1 {}\n" + Self.clashExtension
        let described = ["Alpha", "Beta"].map { name in
            DescribedTarget(
                name: name,
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/\(name)",
                sources: ["Main.swift"],
                c99name: "Alpha"
            )
        }
        guard let inputs = Self.reductionInputs(
            files: ["Alpha": [(name: "Main.swift", source: alpha)], "Beta": [(name: "Main.swift", source: beta)]],
            described: described,
            unwalkedTarget: nil,
            unwalkedFile: nil,
            reversesRecords: false
        ) else {
            Issue.record("the package couldn't be written")
            return
        }
        let whole = Self.wholeWalk(inputs)
        let groups = whole.coupling.report.types.filter { $0.identity.kindClass == .group }

        #expect(Self.checkReduction(Self.reducedWalk(inputs), against: whole))
        #expect(groups.map(\.identity.typePath) == ["Array"])
        #expect(groups.map(\.identity.module) == ["Alpha"])
        #expect(whole.coupling.warnings.contains { $0.message.contains("map to one identity") })
    }
}
