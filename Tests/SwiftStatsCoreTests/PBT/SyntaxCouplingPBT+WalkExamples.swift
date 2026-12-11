//
//  SyntaxCouplingPBT+WalkExamples.swift
//  SwiftStatsCoreTests
//
//  More named examples of the syntax coupling properties (M7b, design
//  §9.4), each calling its property's shared check: a hand-written
//  package of two targets, one dashed, whose type has a twin under `#if`
//  in another file, measured in reverse; a file of cycles and edges given
//  a byte order mark and CR LF line ends; and a hand-written file of every
//  receiver kind and a placed subscript, under the corpus walks' laws.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// A hand-written package's files, by target: `Twin` is a struct in
    /// `Model.swift` and, under `#if TWIN`, a class in `Base.swift`, which
    /// SwiftCodeMetrics would read first only in code point order.
    static let twinFiles: [String: [(name: String, source: String)]] = [
        "Core": [
            (name: "Base.swift", source: "public protocol Shape {}\n\n#if TWIN\nfinal class Twin {\n}\n#endif\n"),
            (
                name: "Model.swift",
                source: "public struct Twin: Shape {\n    let size: Int\n}\n\n"
                    + "struct Holder {\n    let twin: Twin\n    let shape: any Shape\n}\n"
            )
        ],
        "kit-App": [
            (
                name: "Use.swift",
                source: "import Core\n\nstruct User {\n    let holder: Holder\n    let shape: any Shape\n}\n"
            )
        ]
    ]

    /// A file of one type whose method calls through every receiver kind,
    /// and a subscript whose parameters SwiftCodeMetrics counts on its
    /// accessors.
    static let receiverSource = """
        struct Counter {
            var total = 0

            static func make() -> Counter {
                Counter()
            }

            func step(by amount: Int, times: Int) -> Int {
                amount * times
            }

            subscript(row: Int, column: Int) -> Int {
                get { row + column }
                set { total = newValue }
            }

            mutating func run() {
                let made = Counter.make()
                total = step(by: 1, times: 2) + made.step(by: 3, times: 4)
                total += self.step(by: 5, times: 6)
                let text = String(total).uppercased().lowercased()
                let other: Counter = .make()
                print(text, other.total)
            }
        }

        """

    /// `targets` with their order, and each one's files, reversed.
    static func reversed(_ targets: [TargetSummary]) -> [TargetSummary] {
        targets.reversed().map { target in
            TargetSummary(
                name: target.name,
                type: target.type,
                isTest: target.isTest,
                path: target.path,
                files: target.files.reversed(),
                dependencies: target.dependencies
            )
        }
    }

    @Test("a hand-written two-target package with a twin under #if in another file measures alike in reverse")
    func twinOrderExample() throws {
        let described = Self.twinFiles.keys.sorted().map { name in
            DescribedTarget(
                name: name,
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/\(name)",
                sources: (Self.twinFiles[name] ?? []).map(\.name).sorted()
            )
        }
        let made = try CouplingPackage(files: Self.twinFiles, described: described)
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
        #expect(made.targets.count == 2)
        #expect(original.coupling.report.types.contains { $0.typePath == "Twin" })
        #expect(original.coupling.report.typeEdges.contains { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Twin"
        })
    }

    @Test("a byte order mark and CR LF line ends on a file of cycles and edges change no coupling value, edge or cycle")
    func byteOrderMarkExample() throws {
        let plain = Array((Self.cycleSource + Self.edgeSource).utf8)
        let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]
        let marked = byteOrderMark + plain.flatMap { byte -> [UInt8] in
            byte == UInt8(ascii: "\n") ? [UInt8(ascii: "\r"), byte] : [byte]
        }
        let before = try Self.measuredFile(plain, path: "Sources/Lib/File.swift")
        let after = try Self.measuredFile(marked, path: "Sources/Lib/File.swift")

        #expect(Self.checkTrivia(before: Self.triviaView(before), after: Self.triviaView(after)))
        #expect(after.coupling.report.typeCycles.count == 3)
        #expect(after.coupling.report.typeEdges.isEmpty == false)
        #expect(after.records.contains { $0.coupling?.fanOut != nil })
    }

    @Test("a hand-written file calling through every receiver kind keeps receiversSumToFanOut's laws")
    func receiverExample() throws {
        let measured = try Self.measuredAlone(Array(Self.receiverSource.utf8), path: "Sources/Lib/Counter.swift")
        let fanOuts = Self.fanOuts(measured.measured.records)
        let run = try #require(fanOuts.first { $0.key.contains("run()") }?.fanOut)

        #expect(Self.checkReceivers(fanOuts))
        #expect(run.chained > 0)
        #expect(run.implicitMember > 0)
        #expect(run.distinctBaseNames < run.headline)
    }

    @Test("a hand-written file's functions and placed subscript keep parameterCountsAgree's law")
    func parameterExample() throws {
        let measured = try Self.measuredAlone(Array(Self.receiverSource.utf8), path: "Sources/Lib/Counter.swift")
        let pairs = Self.parameterPairs(measured.measured, inputs: measured.inputs)
        let placed = measured.measured.records.filter { $0.coupling?.status == .placed }.map(\.key)

        #expect(Self.checkParameterCounts(pairs))
        #expect(pairs.contains { placed.contains($0.key) && $0.library == 2 && $0.own == 2 })
        #expect(pairs.contains { $0.own == 2 && placed.contains($0.key) == false })
    }
}
