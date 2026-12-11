//
//  TypeDiffTests+Scan.swift
//  SwiftStatsCoreTests
//
//  The diff of two real scans of one library by one build (M7b, design
//  §8.1–§8.3): a function that now calls two methods and bumps a mutable
//  global gets its fan-out and shared-state deltas with their directions
//  and no receiver count; a type that gained a cohesive member, one that
//  became a class, two that now hold each other, one added and one
//  removed fill the per-type block; and the `coupling.*` roll-ups that
//  moved are deltas of the `swiftstats` collector, with design §8.3's
//  directions. A coupling count on one side only, as when a subscript
//  gains explicit accessors, is no delta (design §8.1), while the other
//  metrics keep their deltas to and from null.
//

@testable import SwiftStatsCore
import Testing

extension TypeDiffTests {
    /// The per-function coupling metrics of design §8.1.
    static let couplingNames: Set = [
        "fanOut", "fanOutImplicitMember", "fanOutChained", "distinctBaseNames", "macroExpansions",
        "defaultedParameters", "variadicParameters", "inoutParameters", "closureParameters",
        "escapingClosureParameters", "globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs",
        "singletonRefs"
    ]

    /// The library before.
    static let before = [
        "Sources/Lib/Lib.swift": """
            public var counter = 0

            public struct Box {
                let side: Int
                let depth: Int

                public func area() -> Int { side * side }

                public func deep() -> Int { depth }
            }

            public struct Holder {
                let box: Box
            }

            public final class Ping {
                var count = 0
            }

            public final class Pong {
                var count = 0
            }

            public struct Gone {}

            public func tally(_ box: Box) -> Int {
                box.area()
            }

            """
    ]

    /// The library after.
    static let after = [
        "Sources/Lib/Lib.swift": """
            public var counter = 0

            public struct Box {
                let side: Int
                let depth: Int

                public func area() -> Int { side * side }

                public func deep() -> Int { depth }

                public func both() -> Int { side + depth }
            }

            public final class Holder {
                let box: Box

                init(box: Box) { self.box = box }
            }

            public final class Ping {
                var count = 0
                var pong: Pong?
            }

            public final class Pong {
                var count = 0
                var ping: Ping?
            }

            public struct Fresh {}

            public func tally(_ box: Box) -> Int {
                counter += 1
                return box.area() + box.deep()
            }

            """
    ]

    @Test("two scans by one build diff their records' coupling, their types and their coupling roll-ups")
    func scannedDiff() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let old = try SnapshotHarness.stored(Self.before, commit: "c1", in: made.store)
        let new = try SnapshotHarness.stored(Self.after, commit: "c2", in: made.store)

        let diff = SnapshotDiff.diff(old, new)

        #expect(Self.own(diff)?.outcome == .compared)
        let key = "Lib::func tally(_: Box) -> Int"
        let tally = try #require(diff.functions.first { $0.key == key }, "\(diff.functions)")
        #expect(Self.texts(tally.metrics.filter { Self.couplingNames.contains($0.metric) }) == [
            "distinctBaseNames 1 → 2 (neutral)", "fanOut 1 → 2 (lower-is-better)", "globalRefs 0 → 1 (neutral)",
            "mutableGlobalRefs 0 → 1 (lower-is-better)"
        ])
        #expect(diff.functions.flatMap(\.metrics).contains { $0.metric.hasPrefix("receiver") } == false)
        let types = Dictionary(diff.types.map { ($0.identity.typePath, $0) }) { first, _ in first }
        #expect(diff.types.map(\.identity.typePath) == ["Box", "Fresh", "Gone", "Holder", "Ping", "Pong"])
        #expect(types["Fresh"]?.status == .added && types["Gone"]?.status == .removed)
        #expect(Self.texts(types["Box"]?.metrics ?? []) == [
            "lcom4 2 → 1 (lower-is-better)", "nom 2 → 3 (lower-is-better)"
        ])
        #expect(types["Holder"]?.facts == ["kind: struct → class"])
        #expect(Self.texts(types["Ping"]?.metrics ?? []) == [
            "caWithinModule 0 → 1 (neutral)", "ceFamily 0 → 1 (neutral)", "ceTotal 0 → 1 (lower-is-better)",
            "inCycle 0 → 1 (lower-is-better)", "noa 1 → 2 (neutral)"
        ])
        let rollups = diff.rollups.filter { $0.scope == .module && $0.delta.metric.hasPrefix("coupling.") }
        #expect(rollups.allSatisfy { $0.collector == SwiftStatsCollector.name && $0.name == "Lib" })
        let moved = Dictionary(rollups.map { ($0.delta.metric, $0.delta) }) { first, _ in first }
        #expect(moved["coupling.typeCycles"].map { [$0.before, $0.after] } == [0, 1])
        #expect(moved["coupling.typeCycles"]?.direction == .lowerIsBetter)
        #expect(moved["coupling.typesInCycles"].map { [$0.before, $0.after] } == [0, 2])
        #expect(moved["coupling.typeEdges"]?.direction == .neutral)
        #expect(moved["coupling.mutableGlobalUsers"].map { [$0.before, $0.after] } == [0, 1])
        #expect(moved["coupling.mutableGlobalUsers"]?.direction == .lowerIsBetter)
        #expect(moved["coupling.fanOut.total"]?.direction == .lowerIsBetter)
        #expect(moved["coupling.lcom4AboveOne"].map { [$0.before, $0.after] } == [1, 0])
    }

    @Test("a record's coupling metrics are its groups that hold values, never its receivers, status or names")
    func couplingValuesPerGroup() {
        let parameters = ParameterKinds(defaulted: 1, variadic: 2, inOut: 3, closure: 5, escapingClosure: 4)
        let placed = FunctionCoupling(status: .placed, fanOut: nil, parameters: parameters, common: nil)
        let receivers = CallReceivers(
            onSelf: 1,
            onSuper: 2,
            type: 3,
            free: 4,
            implicit: 5,
            implicitMember: 6,
            chain: 7,
            unknown: 8
        )
        let fanOut = FunctionCoupling.FanOut(
            headline: 9,
            implicitMember: 10,
            chained: 11,
            distinctBaseNames: 12,
            macroExpansions: 13,
            byReceiver: receivers
        )
        let common = FunctionCoupling.Common(
            globals: ["a", "b"], mutableGlobals: ["b"], statics: [], mutableStatics: [], singletons: ["s"]
        )
        let accessor = FunctionCoupling(status: .computed, fanOut: fanOut, parameters: nil, common: common)

        #expect(FunctionMetrics.couplingValues(of: nil).isEmpty)
        #expect(FunctionMetrics.couplingValues(of: placed) == [
            "defaultedParameters": 1, "variadicParameters": 2, "inoutParameters": 3, "closureParameters": 5,
            "escapingClosureParameters": 4
        ])
        #expect(FunctionMetrics.couplingValues(of: accessor) == [
            "fanOut": 9, "fanOutImplicitMember": 10, "fanOutChained": 11, "distinctBaseNames": 12,
            "macroExpansions": 13, "globalRefs": 2, "mutableGlobalRefs": 1, "staticRefs": 0, "mutableStaticRefs": 0,
            "singletonRefs": 1
        ])
        let placedNames = FunctionMetrics.couplingValues(of: placed).keys
        #expect(Set(FunctionMetrics.couplingValues(of: accessor).keys).union(placedNames) == Self.couplingNames)
    }

    @Test("""
        a coupling count on one side only is no delta, as when a subscript gains explicit accessors, \
        while a count on both sides and the other metrics' nulls still are
        """)
    func oneSidedCouplingCounts() {
        let receivers = CallReceivers(
            onSelf: 0, onSuper: 0, type: 0, free: 3, implicit: 0, implicitMember: 1, chain: 1, unknown: 0
        )
        let fanOut = FunctionCoupling.FanOut(
            headline: 3, implicitMember: 1, chained: 1, distinctBaseNames: 2, macroExpansions: 1, byReceiver: receivers
        )
        let common = FunctionCoupling.Common(
            globals: ["g"], mutableGlobals: ["g"], statics: [], mutableStatics: [], singletons: []
        )
        let kinds = { (defaulted: Int) in
            ParameterKinds(defaulted: defaulted, variadic: 0, inOut: 0, closure: 0, escapingClosure: 0)
        }
        let row = { (coupling: FunctionCoupling?, cognitive: Int?) -> FunctionRow in
            var row = FunctionRow(
                FindingMapperTests.record(
                    "Lib::subscript(_: Int) -> Int", range: FindingMapperTests.span((1, 1), (1, 1))
                ),
                snapshotId: 0
            )
            row.coupling = coupling
            row.cognitive = cognitive
            return row
        }
        let shorthand = FunctionCoupling(status: .computed, fanOut: fanOut, parameters: kinds(1), common: common)
        let accessors = FunctionCoupling(status: .placed, fanOut: nil, parameters: kinds(2), common: nil)
        let delta = { (old: FunctionRow, new: FunctionRow) -> [String] in
            let found = FunctionMetrics.delta(
                old,
                new,
                counts: FindingCounts(old: [], new: [], tools: []),
                coverage: CoverageMetrics(old: nil, new: nil, compared: []),
                mutation: MutationMetrics(old: nil, new: nil, compared: [])
            )
            return Self.texts(found?.metrics ?? [])
        }

        #expect(delta(row(shorthand, 4), row(accessors, 4)) == ["defaultedParameters 1 → 2 (lower-is-better)"])
        #expect(delta(row(accessors, 4), row(shorthand, 4)) == ["defaultedParameters 2 → 1 (lower-is-better)"])
        #expect(delta(row(shorthand, 4), row(nil, 4)).isEmpty)
        #expect(delta(row(nil, 4), row(shorthand, 4)).isEmpty)
        #expect(delta(row(shorthand, 4), row(accessors, nil)) == [
            "cognitive 4 → nil (lower-is-better)", "defaultedParameters 1 → 2 (lower-is-better)"
        ])
    }
}
