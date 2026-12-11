//
//  SyntaxCouplingPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  The syntax coupling properties' named examples (M7b, design §9.4),
//  each calling its property's shared check: a type referring to a
//  protocol, a class, an enum namespace and itself through a typealias;
//  two referrers of one type and a local type; a 3-cycle and two 2-cycles
//  in one module, numbered by size and then first member; a nesting
//  family's references, which close no cycle; a cycle through a
//  typealias; the first seeded draft with several targets and a twin,
//  measured in reverse; trivia edits of every kind at once in a file of
//  cycles; and the corpus walks' laws on the Coupling fixture's
//  `Receivers.swift` and `Parameters.swift`.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// A file of one type referring to a protocol, a class, an enum
    /// namespace and, through a typealias, a struct.
    static let edgeSource = """
        protocol Shape {}
        final class Box {}
        enum Space {
            static let size = 1
        }
        struct Point {}
        struct Holder {
            typealias Place = Point
            let shape: any Shape
            let box: Box
            let place: Place
            func area() -> Int { Space.size }
        }
        struct Other {
            let shape: any Shape
            func make() {
                struct Scratch {
                    let box: Box
                }
            }
        }

        """

    /// A file of a 3-cycle and two 2-cycles in one module.
    static let cycleSource = """
        struct Alpha { let beta: Beta }
        struct Beta { let alpha: Alpha }
        struct Delta { let gamma: Gamma }
        struct Gamma { let delta: Delta }
        struct One { let two: Two }
        struct Two { let three: Three }
        struct Three { let one: One }

        """

    /// A file of a nesting family referring within itself, and two types
    /// closing a cycle through a typealias.
    static let familySource = """
        struct Outer {
            struct Inner {
                let outer: Outer
            }
            let inner: Inner
        }
        struct Left {
            typealias Other = Right
            let other: Other
        }
        struct Right {
            let left: Left
        }

        """

    /// `text` measured alone as `Sources/Lib/File.swift`.
    static func measuredSource(_ text: String) throws -> ScanMeasurements {
        try measuredFile(Array(text.utf8), path: "Sources/Lib/File.swift")
    }

    /// The stored type of `report` at `path`.
    static func type(_ path: String, in report: SyntaxCouplingReport) throws -> SyntaxTypeValues {
        try #require(report.types.first { $0.typePath == path })
    }

    /// The first draft from the census' seed whose labels hold every one
    /// of `labels`.
    static func seededDraft(holding labels: [String]) throws -> SyntaxModuleDraft {
        var random = SyntaxModuleGenTests.seeded
        for _ in 0..<SyntaxModuleGenTests.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            if Set(labels).isSubset(of: draft.labels) {
                return draft
            }
        }
        throw CocoaError(.featureUnsupported)
    }

    @Test("a type referring to a protocol, a class, an enum and a typealiased struct counts each edge once")
    func edgeExample() throws {
        let measured = try Self.measuredSource(Self.edgeSource)
        let report = measured.coupling.report
        let holder = try Self.type("Holder", in: report)

        #expect(Self.checkEdgeCounts(measured.coupling))
        #expect(holder.ceTotal == 4)
        #expect(report.typeEdges.filter { $0.source.typePath == "Holder" }.count == 4)
        #expect(try Self.type("Shape", in: report).caWithinModule == 2)
    }

    @Test("two referrers of one type and a local type's edge give caWithinModule its distinct sources")
    func referrersExample() throws {
        let measured = try Self.measuredSource(Self.edgeSource)
        let report = measured.coupling.report

        #expect(Self.checkEdgeCounts(measured.coupling))
        #expect(try Self.type("Box", in: report).caWithinModule == 2)
        #expect(report.types.contains { $0.typePath == "Scratch" && $0.localTo.isEmpty == false })
    }

    @Test("a 3-cycle and two 2-cycles are numbered by size, then by first member")
    func cycleExample() throws {
        let report = try Self.measuredSource(Self.cycleSource).coupling.report

        #expect(Self.checkCycles(report))
        #expect(report.typeCycles.map { $0.members.map(\.typePath) } == [
            ["One", "Three", "Two"], ["Alpha", "Beta"], ["Delta", "Gamma"]
        ])
        #expect(try Self.type("Gamma", in: report).cycle == 3)
    }

    @Test("a nesting family's references close no cycle, and a typealias closes one")
    func familyExample() throws {
        let report = try Self.measuredSource(Self.familySource).coupling.report

        #expect(Self.checkCycles(report))
        #expect(report.typeCycles.map { $0.members.map(\.typePath) } == [["Left", "Right"]])
        #expect(try Self.type("Outer.Inner", in: report).cycle == nil)
    }

    @Test("the first seeded draft with several targets, several files and a twin measures alike in reverse")
    func orderExample() throws {
        let draft = try Self.seededDraft(holding: [
            SyntaxModuleDraft.severalTargets, SyntaxModuleDraft.severalFiles, SyntaxModuleDraft.twinType
        ])
        let made = try CouplingPackage(draft)
        defer { made.remove() }
        let measure = { (targets: [TargetSummary]) in
            PackageScanner.measure(
                targets,
                root: made.root,
                configuration: Self.configuration,
                moduleNames: made.names,
                platformTable: Self.table
            )
        }
        let original = measure(made.targets)

        let permuted = measure(Self.reversed(made.targets))

        #expect(Self.checkOrderFree(original: Self.json(original.coupling), permuted: Self.json(permuted.coupling)))
        #expect(original.coupling.report.types.isEmpty == false)
    }

    @Test("every kind of trivia edit at once in a file of cycles changes no coupling value, edge or cycle")
    func triviaExample() throws {
        let source = try FunctionIdentityPBT.corpusSource(Self.cycleSource + Self.edgeSource)
        let edits = TriviaEditGen.kinds.enumerated().map { index, kind in
            FunctionIdentityPBT.edit(kind, index * 5 + 2, amount: index % 3 + 1, span: index + 1, variant: index)
        }
        let trivia = TriviaCase(source: source, fileIndex: 0, drawn: edits)
        let before = try Self.measuredFile(source.bytes, path: "Sources/Lib/File.swift")
        let after = try Self.measuredFile(trivia.edited, path: "Sources/Lib/File.swift")

        #expect(Self.checkTrivia(before: Self.triviaView(before), after: Self.triviaView(after)))
        #expect(trivia.kept.contains { $0.kind == .lineBreak })
        #expect(before.coupling.report.typeCycles.count == 3)
    }

    @Test("the Coupling fixture's receivers and parameters files keep the corpus walks' laws")
    func corpusExample() throws {
        let receivers = try Self.measuredAlone("Coupling/Sources/CouplingCore/Receivers.swift")
        let parameters = try Self.measuredAlone("Coupling/Sources/CouplingCore/Parameters.swift")
        let pairs = Self.parameterPairs(parameters.measured, inputs: parameters.inputs)

        #expect(Self.checkReceivers(Self.fanOuts(receivers.measured.records)))
        #expect(Self.fanOuts(receivers.measured.records).contains { $0.fanOut.chained > 0 })
        #expect(Self.checkParameterCounts(pairs))
        #expect(pairs.contains { ($0.own ?? 0) > 1 })
    }
}
