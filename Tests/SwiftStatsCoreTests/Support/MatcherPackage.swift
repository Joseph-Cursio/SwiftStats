//
//  MatcherPackage.swift
//  SwiftStatsCoreTests
//
//  A small library and the property tests a case writes for it, scanned
//  without SwiftPM, for the tests of the rule that links them (PRD §7.11).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A library with members of every kind the link rule tells apart, and the
/// property tests that check them.
enum MatcherPackage {
    /// The library: two types with members of the same names, a `Codable`
    /// type, one with an operator, a protocol extension and a free function.
    static let library = """
        public struct BuildRows {
            public init() {}
            public func report() -> Int { 1 }
            public func scaled(by factor: Int) -> BuildRows { self }
            public static func normal(_ text: String) -> String { text }
            public var total: Int { 1 }
            private func hidden() -> Int { 0 }
        }
        public struct CacheRows {
            public init() {}
            public func report() -> Int { 2 }
            public static func normal(_ text: String) -> String { text }
        }
        public struct Entry: Codable {
            public init() {}
            public init(from decoder: any Decoder) throws {}
            public func encode(to encoder: any Encoder) throws {}
        }
        public struct Weight {
            public init() {}
            public static func + (lhs: Weight, rhs: Weight) -> Weight { lhs }
        }
        extension Sequence {
            public func tally() -> Int { 0 }
            public static func nothing() -> Int { 0 }
            public static var nowhere: Int { 0 }
        }
        public func fold(_ values: [Int]) -> Int { 0 }
        extension BuildRows {
            public static var empty: BuildRows { BuildRows() }
            public static func normal(_ text: String, keeping kept: Int) -> String { text }
            public func contains(_ row: Int) -> Bool { false }
            public func each(_ body: (Int) -> Void) {}
            public static func report() -> Int { 3 }
        }
        public typealias Handle = BuildRows
        extension String {
            public func trimmed() -> String { self }
            public static func + (lhs: String, rhs: Weight) -> String { lhs }
        }
        extension Date {
            public func encode(to encoder: any Encoder) throws {}
        }
        public struct Stack<Element> { public init() {} }
        public struct StackFrame { public init() {} }
        extension Stack<(Int) -> Int> {
            public func composed() -> Int { 0 }
        }
        extension CacheRows {
            public typealias Predicate = @Sendable (Int) -> Bool
            public static var empty: CacheRows { CacheRows() }
            public func matching(_ predicate: Predicate) -> Int { 0 }
        }
        public enum Filter { public struct Predicate {} }
        public var origin: Int { 4 }
        extension Stack<Int> {
            public func summed() -> Int { 0 }
        }
        """

    /// The keys of the library's functions, by the names the tests use.
    static let functions = [
        "BuildRows.report": "Lib::BuildRows::func report() -> Int",
        "BuildRows.reportAll": "Lib::BuildRows::static func report() -> Int",
        "BuildRows.scaled": "Lib::BuildRows::func scaled(by: Int) -> BuildRows",
        "BuildRows.normal": "Lib::BuildRows::static func normal(_: String) -> String",
        "BuildRows.total": "Lib::BuildRows::var total: Int { get }",
        "BuildRows.hidden": "Lib::BuildRows::func hidden() -> Int @ Sources/Lib/Lib.swift",
        "CacheRows.report": "Lib::CacheRows::func report() -> Int",
        "CacheRows.empty": "Lib::CacheRows::static var empty: CacheRows { get }",
        "CacheRows.matching": "Lib::CacheRows::func matching(_: Predicate) -> Int",
        "CacheRows.normal": "Lib::CacheRows::static func normal(_: String) -> String",
        "Entry.encode": "Lib::Entry::func encode(to: any Encoder) throws",
        "Date.encode": "Lib::Date::func encode(to: any Encoder) throws",
        "Weight.+": "Lib::Weight::static func +(lhs: Weight, rhs: Weight) -> Weight",
        "Sequence.tally": "Lib::Sequence::func tally() -> Int",
        "Sequence.nowhere": "Lib::Sequence::static var nowhere: Int { get }",
        "Sequence.nothing": "Lib::Sequence::static func nothing() -> Int",
        "fold": "Lib::func fold(_: [Int]) -> Int",
        "BuildRows.empty": "Lib::BuildRows::static var empty: BuildRows { get }",
        "BuildRows.normalKeeping": "Lib::BuildRows::static func normal(_: String, keeping: Int) -> String",
        "BuildRows.contains": "Lib::BuildRows::func contains(_: Int) -> Bool",
        "BuildRows.each": "Lib::BuildRows::func each(_: (Int) -> Void)",
        "String.trimmed": "Lib::String::func trimmed() -> String",
        "String.+": "Lib::String::static func +(lhs: String, rhs: Weight) -> String",
        "Stack.composed": "Lib::Stack<(Int) -> Int>::func composed() -> Int",
        "origin": "Lib::var origin: Int { get }",
        "Stack.summed": "Lib::Stack<Int>::func summed() -> Int"
    ]

    /// A property test called `name` whose property is `body`.
    static func property(_ name: String, _ body: String) -> String {
        "@Test func \(name)() async { await propertyCheck(input: Gen.int()) { value in \(body) } }\n"
    }

    /// The targets, the first test target of the files `sources`.
    private static func describedTargets(sources: [String]) -> [DescribedTarget] {
        [
            DescribedTarget(
                name: "Lib",
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/Lib",
                sources: ["Lib.swift"]
            ),
            DescribedTarget(
                name: "Kit",
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/Kit",
                sources: ["Kit.swift"]
            ),
            DescribedTarget(
                name: "LibTests",
                type: "test",
                moduleType: "SwiftTarget",
                path: "Tests/LibTests",
                sources: sources,
                targetDependencies: ["Kit", "Lib"]
            ),
            DescribedTarget(
                name: "KitTests",
                type: "test",
                moduleType: "SwiftTarget",
                path: "Tests/KitTests",
                sources: ["KitTests.swift"],
                targetDependencies: ["Kit", "Lib"]
            )
        ]
    }

    /// The library, and another of one function, with `files`, under
    /// `Tests/LibTests/`, and another test target of one typealias: its
    /// records, by key, and the property tests' links.
    static func measured(
        _ files: [String: String]
    ) throws -> (records: [String: FunctionRecord], links: PropertyTestLinks) {
        let tests = Dictionary(uniqueKeysWithValues: files.map { ("Tests/LibTests/" + $0.key, $0.value) })
        let described = describedTargets(sources: files.keys.sorted())
        let package = try TemporaryPackage(
            tests.merging([
                "Sources/Kit/Kit.swift": "public func unfold(_ value: Int) -> [Int] { [] }\n",
                "Sources/Lib/Lib.swift": library,
                "Tests/KitTests/KitTests.swift": "typealias Elsewhere = BuildRows\n@Test func kit() {}\n"
            ]) { first, _ in first },
            targets: described
        )
        defer { package.remove() }
        let targets = TargetResolver.resolve(DescribedPackage(name: "Package", targets: described))
        let measured = PackageScanner.measure(
            targets,
            root: package.root,
            configuration: SwiftStatsConfiguration(),
            moduleNames: ModuleNames(targets: described),
            platformTable: .located
        )
        let records = Dictionary(measured.records.map { ($0.key, $0) }) { first, _ in first }
        return (records, PropertyTestLinks(measured: measured, findings: [], targets: targets))
    }

    /// The names of the functions each property test of `files` (under
    /// `Tests/LibTests/`) checks, sorted, by test; a test that checks none
    /// is absent.
    static func checked(_ files: [String: String]) throws -> [String: [String]] {
        let measured = try measured(files)
        var checked: [String: [String]] = [:]
        for (name, key) in functions {
            for test in try tests(of: key, in: measured) {
                checked[test, default: []].append(name)
            }
        }
        return checked.mapValues { $0.sorted() }
    }

    /// The names of the property tests in `measured` that check the function
    /// of the key given, sorted.
    static func tests(
        of key: String,
        in measured: (records: [String: FunctionRecord], links: PropertyTestLinks)
    ) throws -> [String] {
        let record = try #require(measured.records[key], "no \(key)")
        let keys = measured.links.linked(.suggestion(on: record, partner: nil)).testKeys
        let names = keys.map { test in
            let function = test.components(separatedBy: "func ").last?.prefix { $0 != "(" }
            return function.map(String.init) ?? test
        }
        return names.sorted()
    }
}

extension PropertyCandidate {
    /// A suggestion on `record`, paired with `partner` when it is given.
    static func suggestion(on record: FunctionRecord, partner: String?) -> Self {
        Self(
            identity: "0x0000000000000001",
            population: .algebraic,
            template: "idempotence",
            tier: "Strong",
            score: PropertyHarness.Row(identity: "", location: "").score,
            blocked: false,
            function: record.name,
            typeName: record.typePath,
            location: FindingLocation(
                file: record.file,
                line: record.range.start.line,
                column: nil,
                attachedTo: .function,
                owner: record.key
            ),
            site: .production,
            unmapped: nil,
            generated: false,
            identityCollision: false,
            partner: partner,
            partnerKey: nil
        )
    }
}
