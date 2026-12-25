@testable import SwiftStatsCore
import Testing

/// Functions declared in the default of an enum case's associated value
/// (PRD §6.1, since 2026-12-24): they are keyed under the case, as under a
/// stored property's initialiser, so they are no members of the enum or of
/// a type nested in it. Their keys are SwiftCodeMetrics' for the same
/// functions.
@Suite("Functions in an enum case's default value")
struct EnumCaseDefaultTests {
    /// A source and the keys of its functions named `fit`.
    struct Sample: Sendable, CustomTestStringConvertible {
        /// What holds the case.
        let testDescription: String
        /// The source.
        let source: String
        /// The keys, in source order.
        let keys: [String]
    }

    /// The file segment a file-scoped key ends in.
    private static let fileSegment = " @ Sources/Lib/File.swift"
    /// A default value that declares a type `Pad` with a function.
    private static let pad = "{ struct Pad { func fit() -> Int { 1 } }; return Pad().fit() }()"

    /// Enum cases with a default value.
    static let samples = [
        Sample(
            testDescription: "a case",
            source: "enum Shape { case circle(size: Int = \(pad)) }",
            keys: ["Lib::Shape::case circle <default> / Pad::func fit() -> Int"]
        ),
        Sample(
            testDescription: "no local type around the function",
            source: "enum Shape { case circle(Int = { func fit() -> Int { 1 }; return fit() }()) }",
            keys: ["Lib::Shape::case circle <default> / func fit() -> Int"]
        ),
        Sample(
            testDescription: "two values of one case",
            source: "enum Shape { case box(wide: Int = \(pad), high: Int = \(pad)) }",
            keys: [
                "Lib::Shape::case box <default> / Pad::func fit() -> Int",
                "Lib::Shape::case box <default> / Pad::func fit() -> Int #2"
            ]
        ),
        Sample(
            testDescription: "two cases of one declaration, one of them escaped",
            source: "enum Shape { case dot, `default`(Int = \(pad)), box(Int = \(pad)) }",
            keys: [
                "Lib::Shape::case `default` <default> / Pad::func fit() -> Int",
                "Lib::Shape::case box <default> / Pad::func fit() -> Int"
            ]
        ),
        Sample(
            testDescription: "a private enum",
            source: "private enum Shape { case circle(Int = \(pad)) }",
            keys: ["Lib::Shape::case circle <default>\(fileSegment) / Pad::func fit() -> Int"]
        ),
        Sample(
            testDescription: "a case inside #if",
            source: "enum Shape {\n#if DEBUG\ncase circle(Int = \(pad))\n#endif\n}",
            keys: ["Lib::Shape::case circle <default> #if DEBUG / Pad::func fit() -> Int"]
        ),
        Sample(
            testDescription: "an enum in the closure",
            source: "enum Shape { case box(Int = { enum Pad { case one(Int = \(pad)) }; return 1 }()) }",
            keys: ["Lib::Shape::case box <default> / Pad::case one <default> / Pad::func fit() -> Int"]
        )
    ]

    /// The keys SwiftCodeMetrics gives `source`'s functions.
    private static func metricsKeys(_ source: String) throws -> Set<String> {
        let harness = try SyntaxCouplingHarness.single(source)
        return Set(harness.syntax.modules.flatMap(\.analysis.functions).map(\.key.description))
    }

    @Test(
        "a function in a case's default value is local to the case, and has SwiftCodeMetrics' key",
        arguments: samples
    )
    func keysUnderTheCase(sample: Sample) throws {
        let found = CollectorHarness.collect(sample.source).filter { $0.name == "fit" }

        #expect(found.map(\.key) == sample.keys)
        #expect(found.allSatisfy { $0.access == .local })
        #expect(found.allSatisfy { $0.typePath == nil && $0.typeFile == nil && $0.parentKey == nil })
        #expect(try Self.metricsKeys(sample.source).isSuperset(of: sample.keys))
    }

    @Test("a member of a nested type keeps its key and type path beside a local type of its name")
    func namesakeOfANestedType() {
        let source = """
            enum Shape {
                case circle(size: Int = \(Self.pad))
                struct Pad { func fit() -> Int { 3 } }
            }

            """
        let (records, warnings) = KeyCollisions.resolve(CollectorHarness.collect(source))

        #expect(records.map(\.key) == [
            "Lib::Shape::case circle <default> / Pad::func fit() -> Int", "Lib::Shape.Pad::func fit() -> Int"
        ])
        #expect(records.map(\.typePath) == [nil, "Shape.Pad"])
        #expect(records.map(\.access) == [.local, .internal])
        #expect(warnings.isEmpty)
    }

    @Test("two local enums of one name have their cases numbered, as SwiftCodeMetrics numbers them")
    func siblingLocalEnums() throws {
        let local = "enum Shape { case circle(Int = \(Self.pad)) }"
        let source = "func outer() { if true { \(local) } else { \(local) } }"
        let scope = "Lib::func outer() / Shape::case circle <default>"
        let found = CollectorHarness.collect(source).filter { $0.name == "fit" }

        #expect(found.map(\.key) == [scope + " / Pad::func fit() -> Int", scope + " #2 / Pad::func fit() -> Int"])
        #expect(found.map(\.parentKey) == ["Lib::func outer()", "Lib::func outer()"])
        #expect(try Self.metricsKeys(source).isSuperset(of: found.map(\.key)))
    }
}
