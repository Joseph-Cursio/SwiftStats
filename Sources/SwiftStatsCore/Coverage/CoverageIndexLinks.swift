//
//  CoverageIndexLinks.swift
//  SwiftStatsCore
//
//  Tests per public function (M5, PRD §7.8), read from the index the
//  coverage build wrote (`TestCallGraph`): a test is linked to a function
//  when its target's own test process ran the function and the test refers
//  to it, itself or through the helpers and fixtures of its target that it
//  uses, however many steps away. The compiler resolved each reference, so
//  overloads that differ only in types are told apart, and a call counts
//  however it is written: an implicit `.init(…)`, an operator, a
//  subscript, a bare `f`.
//
//  A test uses a fixture when it, or a helper it uses, reads the property;
//  the property's initial value then counts. It also uses what its framework
//  runs before it: a Swift Testing suite's own initialiser, the one it can
//  call without arguments, for a test that isn't static, or an XCTest
//  class's own `setUp()` and `setUpWithError()`. Those of a superclass count only where the class's
//  own call them.
//
//  How many tests refer to the function themselves is counted too. A
//  helper is read whole, whichever part of it a test needs, and a fixture
//  is often no more than an input, so the tests that reach a function only
//  through them say less about it.
//
//  A call through a protocol's requirement, or of a method that is
//  overridden, counts for each function it may run when the test, its
//  helpers or fixtures name a type whose values run that function, or use a
//  member of one, or the test's file is named for the type that declares it
//  (`TestNameMatcher`).
//

import Foundation

/// Links production functions to the tests that refer to them, by the
/// coverage build's index.
struct CoverageIndexLinks {
    /// What one test reaches.
    private struct Reach {
        /// The production functions it refers to, by key.
        var direct: Set<String> = []
        /// Those its helpers and fixtures refer to, too.
        var all: Set<String> = []
    }

    /// A type, as the records of its members name it.
    private struct TypeName: Hashable {
        /// Its target.
        let module: String
        /// Its path.
        let path: String
        /// Its file when only that file sees it, which another file's type
        /// of the same path isn't.
        let file: String?

        /// The type `record` is a member of; nil for a free function.
        init?(of record: FunctionRecord) {
            guard let typePath = record.typePath else {
                return nil
            }
            module = record.module
            path = typePath
            file = record.typeFile
        }
    }

    /// What each framework runs before the tests of each type.
    private struct SetUps {
        /// The nodes of these functions, by type, by framework.
        private var nodes: [TestFramework: [TypeName: Set<TestCallGraph.Node>]] = [:]

        /// The set-ups among `measured`'s test helpers.
        init(in measured: ScanMeasurements) {
            var defaulted: [TypeName: Set<TestCallGraph.Node>] = [:]
            for record in measured.records where record.role == .helper {
                let signature = measured.signatures[record.file]?[record.range.start]
                guard let type = TypeName(of: record), let parameters = signature?.parameters else {
                    continue
                }
                for framework in TestFramework.allCases where Self.names(framework).contains(record.name) {
                    if parameters.isEmpty {
                        nodes[framework, default: [:]][type, default: []].insert(.record(record.key))
                    } else if framework == .swiftTesting, parameters.allSatisfy(\.isOptional) {
                        defaulted[type, default: []].insert(.record(record.key))
                    }
                }
            }
            // Swift calls `init()` when there is one.
            nodes[.swiftTesting, default: [:]].merge(defaulted) { plain, _ in plain }
        }

        /// The names of the functions that `framework` runs, without
        /// arguments, before each test of their type.
        private static func names(_ framework: TestFramework) -> Set<String> {
            switch framework {
            case .swiftTesting:
                ["init"]

            case .xctest:
                ["setUp", "setUpWithError"]
            }
        }

        /// The nodes of what runs before `kept`: none for a static test,
        /// which is run without making a value of its suite.
        func before(_ kept: CoverageKeptTests.Test, isStatic: Bool) -> Set<TestCallGraph.Node> {
            guard isStatic == false, let type = TypeName(of: kept.record) else {
                return []
            }
            return nodes[kept.test.framework]?[type] ?? []
        }
    }

    /// The rule the report labels the counts with.
    static let rule = "by the coverage build's index: the test's target ran it and the test refers to it, itself or "
        + "through the helpers and fixtures it uses"

    /// The production functions the index has a symbol for, by key.
    private let known: Set<String>
    /// Their USRs, by key.
    let symbols: [String: [SpelledName]]
    /// The number of tests of each target that refer to each production
    /// function themselves, by key, by target.
    private let direct: [String: [String: Int]]
    /// The number that do so themselves or through helpers and fixtures.
    private let all: [String: [String: Int]]

    /// The links of the tests of `measured`, the package at `root` with `targets`
    /// whose coverage build's index is `snapshot`; the tests
    /// `skipPatterns` (the run's `--skip` regexes) match are left out.
    init(
        snapshot: IndexSnapshot,
        measured: ScanMeasurements,
        targets: [TargetSummary],
        root: URL,
        skipPatterns: [String]
    ) {
        let graph = TestCallGraph(
            snapshot: snapshot,
            scan: IndexAdapter.Scan(
                root: root,
                records: measured.records.sorted(by: PackageScanner.recordOrder),
                types: measured.types,
                files: measured.files,
                targets: targets,
                topLevelLines: measured.topLevelLines,
                fileScopedTypes: measured.fileScopedTypes,
                warnings: measured.warnings,
                macroArguments: measured.macroArguments
            ),
            traits: measured.testTraits
        )
        known = graph.production
        symbols = graph.symbols
        let setUps = SetUps(in: measured)
        let named = Self.functionsByTestName(measured)
        var directCounts: [String: [String: Int]] = [:]
        var allCounts: [String: [String: Int]] = [:]
        for kept in CoverageKeptTests.kept(in: measured, skipPatterns: skipPatterns) {
            let reach = Self.reach(
                of: .record(kept.record.key),
                setUps: setUps.before(kept, isStatic: graph.typeMethods.contains(kept.record.key)),
                named: named[TestNameMatcher.testName(of: kept.test.file)] ?? [],
                in: graph
            )
            for key in reach.direct {
                directCounts[key, default: [:]][kept.test.module, default: 0] += 1
            }
            for key in reach.all {
                allCounts[key, default: [:]][kept.test.module, default: 0] += 1
            }
        }
        direct = directCounts
        all = allCounts
    }

    /// The members of the production types each test file is named for, by
    /// the file's test name.
    private static func functionsByTestName(_ measured: ScanMeasurements) -> [String: Set<String>] {
        let matcher = TestNameMatcher(testFiles: measured.tests.map(\.file))
        var found: [String: Set<String>] = [:]
        for record in measured.records where record.role == .production {
            let type = record.typePath.flatMap { TypePathMatch.components(of: $0).last }
            for name in type.map(matcher.matches(type:)) ?? [] {
                found[name, default: []].insert(record.key)
            }
        }
        return found
    }

    /// What the test `test` reaches in `graph`, with `setUps` run before
    /// it, in a file named for the functions `named`.
    private static func reach(
        of test: TestCallGraph.Node,
        setUps: Set<TestCallGraph.Node>,
        named: Set<String>,
        in graph: TestCallGraph
    ) -> Reach {
        var pending = [test] + setUps
        var seen = Set(pending)
        var reach = Reach()
        var types: Set<SpelledName> = []
        var uncertain: Set<TestCallGraph.Uncertain> = []
        // A type met late can settle a call met early, whose function can
        // then lead to more, so this goes on until nothing is added.
        while pending.isEmpty == false {
            while let node = pending.popLast() {
                guard let references = graph.references[node] else {
                    continue
                }
                reach.all.formUnion(references.production)
                types.formUnion(references.types)
                uncertain.formUnion(references.uncertain)
                pending += references.helpers.filter { seen.insert($0).inserted }
            }
            for call in uncertain where runs(call, types: types, named: named) {
                uncertain.remove(call)
                if case .record(let key) = call.node, graph.production.contains(key) {
                    reach.all.insert(key)
                } else if seen.insert(call.node).inserted {
                    pending.append(call.node)
                }
            }
        }
        if let own = graph.references[test] {
            let settled = own.uncertain.compactMap { call -> String? in
                guard case .record(let key) = call.node, reach.all.contains(key),
                      runs(call, types: types, named: named) else {
                    return nil
                }
                return key
            }
            reach.direct = own.production.union(settled)
        }
        return reach
    }

    /// Whether the call `call` counts for its function: `types`, those the
    /// test uses, hold one whose values run it, or it is one of the
    /// functions `named`.
    private static func runs(_ call: TestCallGraph.Uncertain, types: Set<SpelledName>, named: Set<String>) -> Bool {
        if call.types.isDisjoint(with: types) == false {
            return true
        }
        if case .record(let key) = call.node {
            return named.contains(key)
        }
        return false
    }

    /// How many tests of `targets`, the test targets that ran `record`,
    /// refer to it; nil when the index has no symbol for it.
    func linkedTests(of record: FunctionRecord, targets: [String]) -> CoverageTestCount? {
        guard known.contains(record.key) else {
            return nil
        }
        let count = { (counts: [String: Int]) in
            Set(targets).reduce(0) { $0 + counts[$1, default: 0] }
        }
        return CoverageTestCount(
            all: count(all[record.key, default: [:]]),
            direct: count(direct[record.key, default: [:]])
        )
    }
}
