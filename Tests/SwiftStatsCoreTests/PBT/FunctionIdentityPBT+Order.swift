//
//  FunctionIdentityPBT+Order.swift
//  SwiftStatsCoreTests
//
//  P4.10: collecting a target's files in any order, sharing one type
//  access index as a scan does, and resolving collisions gives the same
//  records and the same warnings as collecting them in path order. Its
//  check, its classes, the property, its examples (a target of three
//  files, one copied, so members, a nested function and an extension's
//  members collide across files; a target without a copy; and a test
//  target whose nested classes share a simple name, where file order
//  decides a test method's role today, design B37 awaiting U23, pinned
//  as a known issue), and a meta-test that feeds planted defects'
//  records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.10: a target's files collected in any order.
extension FunctionIdentityPBT {
    /// What P4.10's tally counts when resolving gave a warning, so some
    /// key collided: in 364 of `DeclarationGenTests`'s 1,000 cases, which
    /// P4.10 requires (design D14: `(1 - 0.364)^100`, about 2 * 10^-20, is
    /// the chance a run of 100 misses it; 25 runs, at about 10^-5, left it
    /// counted and printed only). `TargetOrderGen.reordered`, the premise,
    /// in 523 of 1,000, is required (`(1 - 0.523)^100`, about 7 * 10^-33),
    /// and so is `TargetOrderGen.copied`, in 502 of 1,000
    /// (`(1 - 0.502)^100`, about 5 * 10^-31): a copy collected in path
    /// order checks no order.
    static let collided = "keys collided"
    /// What it counts when the drawn order isn't path order and keys
    /// collided, so the order the resolver meets colliding records in
    /// changed: in 271 of the 1,000, which P4.10 requires (design D14:
    /// `(1 - 0.271)^100`, about 2 * 10^-14; 25 runs, at about 4 * 10^-4,
    /// left it counted and printed only).
    static let reorderedCollided = "out of path order with keys colliding"

    /// The targets of the fixture corpus.
    static let fixtureTargets = CorpusTarget.targets(of: SourceCorpus.fixtures)

    /// The files of a target whose members, nested functions and
    /// extensions collide once one file is copied, by path.
    static let orderSources = [
        "Sources/Lib/Gauge.swift": """
            struct Gauge {
                var level = 0
                func read() -> Int {
                    func scaled() -> Int { level * 2 }
                    return scaled()
                }
            }

            """,
        "Sources/Lib/Gauge+Reset.swift": """
            extension Gauge {
                mutating func reset() { level = 0 }
                private func note() {}
            }

            """,
        "Sources/Lib/main.swift": """
            print(Gauge().read())

            """
    ]

    /// The files of a test target, by path, whose two nested classes share
    /// the simple name `Probe`: `Alpha.Probe`, a test case class, and
    /// `Beta.Probe`, which isn't one.
    static let sharedNameSources = [
        "Tests/LibTests/Alpha.swift": """
            import XCTest

            enum Alpha {
                final class Probe: XCTestCase {
                    func testOne() {}
                }
            }

            """,
        "Tests/LibTests/Beta.swift": """
            import Foundation

            enum Beta {
                final class Probe: NSObject {
                    func helper() {}
                }
            }

            """
    ]
    /// The known issue `sharedClassNameOrder` pins: design B37, a nested
    /// test case class's role following file order when another class
    /// shares its simple name, found in the hardening PR and awaiting U23.
    static let sharedNameIssue = """
        B37: awaiting U23 (TestCaseClassIndex keeps one superclass per simple name, the last file's)
        """

    /// Whether `drawn`, the resolved records and warnings of `target`'s
    /// files collected in its drawn order, are `pathOrder`, those of its
    /// files in path order: the same records, compared by key, and the
    /// same warnings. Records an issue for each law that fails.
    static func checkOrder(
        _ target: TargetCase,
        pathOrder: (records: [FunctionRecord], warnings: [ScanWarning]),
        drawn: (records: [FunctionRecord], warnings: [ScanWarning])
    ) -> Bool {
        let old = pathOrder.records.sorted(by: inKeyOrder)
        let new = drawn.records.sorted(by: inKeyOrder)
        let lost = surplus(old.map(\.key), over: new.map(\.key)).joined(separator: "; ")
        let gained = surplus(new.map(\.key), over: old.map(\.key)).joined(separator: "; ")
        let changed = zip(old, new).filter { $0 != $1 && $0.key == $1.key }.map(\.0.key).joined(separator: "; ")
        let oldWarnings = pathOrder.warnings.map(\.message)
        let newWarnings = drawn.warnings.map(\.message)
        return holds(
            [
                (old.count == new.count, "gives \(new.count) records, not \(old.count)"),
                (lost.isEmpty && gained.isEmpty, "loses the keys [\(lost)] and gains [\(gained)]"),
                (changed.isEmpty, "changes the records of [\(changed)]"),
                (oldWarnings == newWarnings, "warns \(newWarnings), not \(oldWarnings)")
            ],
            subject: "collecting \(target.testDescription)"
        )
    }

    /// Whether `first` comes before `second` by key, then file, then start.
    static func inKeyOrder(_ first: FunctionRecord, _ second: FunctionRecord) -> Bool {
        if first.key != second.key {
            return first.key < second.key
        }
        if first.file != second.file {
            return first.file < second.file
        }
        return first.range.start < second.range.start
    }

    /// The classes `target`, whose resolution in path order warned
    /// `warnings`, falls in, for P4.10's tally: the generator's, whether
    /// keys collided, and whether they did with the order drawn out of
    /// path order.
    static func orderLabels(of target: TargetCase, warnings: [ScanWarning]) -> [String] {
        let labels = TargetOrderGen.labels(of: target)
        guard warnings.isEmpty == false else {
            return labels
        }
        let reordered = labels.contains(TargetOrderGen.reordered)
        return (labels + [collided] + (reordered ? [reorderedCollided] : [])).sorted()
    }

    /// The resolved records and warnings of `files`, one target's, in their
    /// order, collected as P4.10's body collects them.
    static func resolvedTarget(
        _ files: [ParsedFile],
        isTestTarget: Bool
    ) -> (records: [FunctionRecord], warnings: [ScanWarning]) {
        let classes = isTestTarget ? TestCaseClassIndex.testCaseClasses(in: files.map(\.tree)) : []
        let contexts = ParsedFileHarness.contexts(of: files, isTestTarget: isTestTarget, testCaseClasses: classes)
        return KeyCollisions.resolve(zip(files, contexts).flatMap { FunctionCollector.collect($0.tree, context: $1) })
    }

    /// The target of `orderSources`, its `Gauge.swift` (second in path
    /// order, after `Gauge+Reset.swift`) copied when
    /// `copies` is set, collected in the order of `keys`.
    static func orderCase(copies: Bool, keys: [Int]) throws -> TargetCase {
        let files = try Self.orderSources.keys.sorted().map { path in
            try #require(CorpusSource(path: path, text: Self.orderSources[path] ?? "", byteOrderMark: false))
        }
        let target = CorpusTarget(name: "Sources/Lib", isTestTarget: false, files: files)
        return TargetCase(target: target, targetIndex: 0, copies: copies, copy: 1, keys: keys)
    }

    // MARK: P4.10

    /// Invariant: collecting a fixture target's files, maybe with one
    /// copied under a new name, in any order, each file walked in a
    /// context sharing the target's type access index, and resolving
    /// collisions, gives the records and warnings path order gives.
    /// Why it holds: PRD §6.1 (keys are the declarations; a collision's
    /// suffix is the record's own file, line and column); `KeyCollisions`
    /// and `TypeAccessIndex` read no file order (renames go by sorted
    /// key, the highest cap wins).
    /// Why it might not: no legitimate exception; the copy makes every key
    /// it declares outside a file scope collide, so resolving has work
    /// in every target, which no fixture target alone gives. Today two
    /// nested classes sharing a simple name in one test target make a
    /// test method's role follow file order (design B37, awaiting U23,
    /// pinned by `sharedClassNameOrder`); no fixture target has such a
    /// pair, so the property doesn't draw it.
    /// Oracle: metamorphic (path order); planted defects: the first
    /// colliding record keeping its key (detected in calibration), a
    /// collision suffix numbering members by their place (meta-test).
    /// Calibration: the law detects a real defect, the shared class name
    /// above, in `sharedClassNameOrder`. No operator mutant can make it
    /// fail through file order, as the hardening PR found: the collector
    /// walks each file alone, `TypeAccessIndex`'s caps are maxima over a
    /// module's declarations, `TestCaseClassIndex` gives one set for the
    /// targets drawn (no fixture target has two classes sharing a simple
    /// name, and a copied file's classes repeat their superclasses; where
    /// two such classes differ, the set follows file order, B37 above),
    /// and `KeyCollisions` groups by key and renames in sorted key order.
    /// The one operator mutant that makes resolving depend on anything
    /// beyond the records, `KeyCollisions` 33:60 (the groups' sort by
    /// `!=`), makes it follow the hash table's iteration order, which the
    /// two collects in one process nearly always share: it passed the
    /// property in 20 of 20 runs, while `copiedTargetBackwards` caught it
    /// in 13 (12 by its pinned keys alone, 1 by the law too).
    /// Tier: Strict (stop-ship).
    @Test(
        "collecting a target's files in any order and resolving collisions gives the same records and warnings",
        .timeLimit(PBTBudget.timeLimit)
    )
    func targetOrderKeepsRecords() async {
        let targets = Self.fixtureTargets
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let cases = TargetOrderGen.cases(in: targets)
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: cases) { target in
            PBTTrace.note(target)
            let files = target.files.compactMap { ParsedFileHarness.decoded($0.data, path: $0.path) }
            guard files.count == target.files.count else {
                Issue.record("a corpus file didn't decode as UTF-8: \(target.name)")
                return
            }
            let resolved = [files, target.order.map { files[$0] }].map { ordered in
                let classes = target.isTestTarget ? TestCaseClassIndex.testCaseClasses(in: ordered.map(\.tree)) : []
                let contexts = ParsedFileHarness.contexts(
                    of: ordered, isTestTarget: target.isTestTarget, testCaseClasses: classes
                )
                let records = zip(ordered, contexts).flatMap { FunctionCollector.collect($0.tree, context: $1) }
                return KeyCollisions.resolve(records)
            }
            Self.orderLabels(of: target, warnings: resolved[0].warnings).forEach(tally.fire)
            if Self.checkOrder(target, pathOrder: resolved[0], drawn: resolved[1]) == false {
                PBTTrace.firstFailure(target, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [TargetOrderGen.reordered, TargetOrderGen.copied, Self.collided, Self.reorderedCollided],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("a target with a copied file collected backwards resolves every collision as in path order")
    func copiedTargetBackwards() throws {
        let target = try Self.orderCase(copies: true, keys: [3, 2, 1, 0])
        let files = try target.files.map { try #require(ParsedFileHarness.decoded($0.data, path: $0.path)) }
        let pathOrder = Self.resolvedTarget(files, isTestTarget: false)
        let drawn = Self.resolvedTarget(target.order.map { files[$0] }, isTestTarget: false)

        #expect(Self.checkOrder(target, pathOrder: pathOrder, drawn: drawn))
        #expect(target.order == [3, 2, 1, 0])
        #expect(pathOrder.warnings.map(\.message) == [KeyCollisions.warningLead + "Lib::Gauge::func read() -> Int"])
        #expect(pathOrder.records.map(\.key).filter { $0.contains("read") }.sorted() == [
            "Lib::Gauge::func read() -> Int @ Sources/Lib/Gauge+Copy.swift",
            "Lib::Gauge::func read() -> Int @ Sources/Lib/Gauge+Copy.swift / func scaled() -> Int",
            "Lib::Gauge::func read() -> Int @ Sources/Lib/Gauge.swift",
            "Lib::Gauge::func read() -> Int @ Sources/Lib/Gauge.swift / func scaled() -> Int"
        ])
    }

    @Test("a target collected in a shuffled order without a copy gives path order's records")
    func shuffledTarget() throws {
        let target = try Self.orderCase(copies: false, keys: [1, 0, 2])
        let files = try target.files.map { try #require(ParsedFileHarness.decoded($0.data, path: $0.path)) }
        let pathOrder = Self.resolvedTarget(files, isTestTarget: false)
        let drawn = Self.resolvedTarget(target.order.map { files[$0] }, isTestTarget: false)

        #expect(Self.checkOrder(target, pathOrder: pathOrder, drawn: drawn))
        #expect(target.order == [1, 0, 2])
        #expect(pathOrder.warnings.isEmpty)
    }

    @Test("nested test classes sharing a simple name give a test method one role in either order (B37, awaiting U23)")
    func sharedClassNameOrder() throws {
        let files = try Self.sharedNameSources.keys.sorted().map { path in
            try #require(CorpusSource(path: path, text: Self.sharedNameSources[path] ?? "", byteOrderMark: false))
        }
        let corpusTarget = CorpusTarget(name: "Tests/LibTests", isTestTarget: true, files: files)
        let target = TargetCase(target: corpusTarget, targetIndex: 0, copies: false, copy: 0, keys: [1, 0])
        let parsed = try target.files.map { try #require(ParsedFileHarness.decoded($0.data, path: $0.path)) }
        let pathOrder = Self.resolvedTarget(parsed, isTestTarget: true)
        let drawn = Self.resolvedTarget(target.order.map { parsed[$0] }, isTestTarget: true)
        let roles = [pathOrder, drawn].map { resolved in
            resolved.records.sorted(by: Self.inKeyOrder).map { "\($0.key): \($0.role.rawValue)" }
        }

        #expect(target.order == [1, 0])
        #expect(roles[1] == ["Lib::Alpha.Probe::func testOne(): test", "Lib::Beta.Probe::func helper(): helper"])
        withKnownIssue(Comment(rawValue: Self.sharedNameIssue)) {
            let agrees = Self.checkOrder(target, pathOrder: pathOrder, drawn: drawn)
            #expect(agrees)
            #expect(roles[0] == roles[1])
        }
    }

    @Test("a planted defect's records fail P4.10's law")
    func orderDefectsDetected() throws {
        let target = try Self.orderCase(copies: true, keys: [3, 2, 1, 0])
        let files = try target.files.map { try #require(ParsedFileHarness.decoded($0.data, path: $0.path)) }
        let pathOrder = Self.resolvedTarget(files, isTestTarget: false)
        let drawn = Self.resolvedTarget(target.order.map { files[$0] }, isTestTarget: false)
        let numbered = drawn.records.enumerated().map { place, record in
            record.replacingKeys(key: record.key + " #\(place)", parentKey: record.parentKey)
        }

        #expect(Self.checkOrder(target, pathOrder: pathOrder, drawn: drawn))
        PlantedDefect.expectDetected("records numbered by their place", sourceLocation: #_sourceLocation) {
            Self.checkOrder(target, pathOrder: pathOrder, drawn: (numbered, drawn.warnings))
        }
    }
}
