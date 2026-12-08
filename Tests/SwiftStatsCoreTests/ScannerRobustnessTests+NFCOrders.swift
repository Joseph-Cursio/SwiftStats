//
//  ScannerRobustnessTests+NFCOrders.swift
//  SwiftStatsCoreTests
//
//  The scan's orders compare texts by their NFC bytes (decided
//  2026-12-08), each checked from both listings of two pairs `String <`
//  gets wrong: a text whose NFC begins another's but is spelled otherwise
//  (`"cafe\u{301}"` and `"caf\u{E9}s"`, which `String <` puts neither
//  before the other), and conjoining jamo whose NFC begins a syllable's
//  text (`"\u{1100}\u{1161}"` and `"\u{AC00}zf"`, which `String <` puts
//  the wrong way round). A path that ends in `.swift` sorts the same
//  either way, so file orders are checked on the comparators. Warnings
//  also read a missing file as an empty one, in the equality check as in
//  the order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The scan's orders on texts.
extension ScannerRobustnessTests {
    /// Pairs of texts in NFC-byte order, each one `String <` gets wrong.
    private static let nfcPairs = [
        ("cafe\u{301}", "caf\u{E9}s"),
        ("\u{1100}\u{1161}", "\u{AC00}zf")
    ]

    /// The pairs, flattened, in the order a sort by NFC bytes gives.
    private static var pairTexts: [String] {
        nfcPairs.flatMap { [$0.0, $0.1] }
    }

    /// Every order of `items`.
    private static func permutations<Item>(of items: [Item]) -> [[Item]] {
        guard items.count > 1 else {
            return [items]
        }
        return items.indices.flatMap { index in
            var rest = items
            let first = rest.remove(at: index)
            return permutations(of: rest).map { [first] + $0 }
        }
    }

    /// Whether `items` sorted by `order` from both listings of each of
    /// `nfcPairs` (made into items by `make`) give the pair in its order,
    /// compared by `text`'s bytes.
    private static func sortsPairs<Item>(
        by order: (Item, Item) -> Bool,
        text: (Item) -> String,
        make: (String) -> Item
    ) -> Bool {
        nfcPairs.allSatisfy { first, second in
            let expected = [Array(first.utf8), Array(second.utf8)]
            let listed = [make(first), make(second)]
            return [listed, listed.reversed()].allSatisfy { input in
                input.sorted(by: order).map { Array(text($0).utf8) } == expected
            }
        }
    }

    /// The bytes of each of `texts`, so equal-looking spellings differ.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        texts.map { Array($0.utf8) }
    }

    @Test("records sort by file and by key in NFC bytes, from either listing")
    func recordsByNFCBytes() throws {
        let record = try #require(CollectorHarness.collect("func probe() { }").first)

        #expect(Self.sortsPairs(by: PackageScanner.recordOrder, text: \.file) { file in
            CollectorHarness.collect("func probe() { }", file: file)[0]
        })
        #expect(Self.sortsPairs(by: PackageScanner.recordOrder, text: \.key) { key in
            record.replacingKeys(key: key, parentKey: nil)
        })
    }

    @Test("types sort by file and by name in NFC bytes, from either listing")
    func typesByNFCBytes() throws {
        let type = try #require(CollectorHarness.types("struct Probe { }").first)
        let copy = { (file: String, name: String) in
            TypeRecord(
                module: type.module,
                kind: type.kind,
                name: name,
                file: file,
                range: type.range,
                strippedLines: type.strippedLines,
                memberCount: type.memberCount,
                isLocal: type.isLocal,
                ifConfig: type.ifConfig,
                conformances: type.conformances
            )
        }

        #expect(Self.sortsPairs(by: PackageScanner.typeOrder, text: \.file) { copy($0, type.name) })
        #expect(Self.sortsPairs(by: PackageScanner.typeOrder, text: \.name) { copy(type.file, $0) })
    }

    @Test("tests sort by file and by key in NFC bytes, from either listing")
    func testsByNFCBytes() {
        let test = { (file: String, key: String) in
            TestRecord(
                key: key,
                module: "LibTests",
                file: file,
                framework: .swiftTesting,
                kind: .example,
                cases: nil,
                assertions: 1,
                trials: nil,
                generated: false
            )
        }

        #expect(Self.sortsPairs(by: PackageScanner.testOrder, text: \.file) { test($0, "LibTests::probe()") })
        #expect(Self.sortsPairs(by: PackageScanner.testOrder, text: \.key) { test("Tests/LibTests/A.swift", $0) })
    }

    @Test("warnings sort by file and by message in NFC bytes, from either listing")
    func warningsByNFCBytes() {
        #expect(Self.sortsPairs(
            by: PackageScanner.warningOrder,
            text: { $0.file ?? "" },
            make: { ScanWarning(file: $0, message: "probe") }
        ))
        #expect(Self.sortsPairs(by: PackageScanner.warningOrder, text: \.message) { message in
            ScanWarning(file: nil, message: message)
        })
    }

    @Test("a warning with no file and one with an empty file tie on the file and sort by message, in every listing")
    func warningsWithoutFileReadAsEmpty() {
        let warnings = [
            ScanWarning(file: nil, message: "b"),
            ScanWarning(file: "", message: "a"),
            ScanWarning(file: nil, message: "a")
        ]

        let listings = Self.permutations(of: warnings)
        #expect(Set(listings).count == (1...warnings.count).reduce(1, *))
        for listed in listings {
            let sorted = listed.sorted(by: PackageScanner.warningOrder)
            #expect(sorted.map(\.message) == ["a", "a", "b"], "listed as \(listed)")
        }
        #expect(PackageScanner.warningOrder(warnings[1], warnings[0]))
        #expect(PackageScanner.warningOrder(warnings[2], warnings[0]))
        #expect(PackageScanner.warningOrder(warnings[1], warnings[2]) == false)
        #expect(PackageScanner.warningOrder(warnings[2], warnings[1]) == false)
    }

    @Test("collided keys are warned about in NFC-byte order, from either listing")
    func collisionWarningsByNFCBytes() {
        let records = CollectorHarness.collect("func first() { }\nfunc second() { }")
        let colliding = Self.pairTexts.flatMap { key in
            records.map { $0.replacingKeys(key: "Lib::" + key, parentKey: nil) }
        }
        let expected = Self.bytes(Self.pairTexts.map { KeyCollisions.warningLead + "Lib::" + $0 })

        for listed in [colliding, colliding.reversed()] {
            let warnings = KeyCollisions.resolve(listed).warnings
            #expect(Self.bytes(warnings.map(\.message)) == expected)
        }
    }

    @Test("targets and their dependencies sort by name in NFC bytes, whichever order SwiftPM lists them in")
    func targetsByNFCBytes() {
        let names = Self.pairTexts
        func describe(dependencies: ([String]) -> [String]) -> [DescribedTarget] {
            names.map { name in
                DescribedTarget(
                    name: name,
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "Sources/" + name,
                    sources: ["A.swift"],
                    targetDependencies: dependencies(names.filter { $0 != name } + ["Base"])
                )
            }
        }
        let forward = describe { $0 }
        let backward = describe { Array($0.reversed()) }

        for listed in [forward, forward.reversed(), backward, backward.reversed()] {
            let targets = TargetResolver.resolve(DescribedPackage(name: "Probe", targets: listed))
            #expect(Self.bytes(targets.map(\.name)) == Self.bytes(names))
            for target in targets {
                #expect(Self.bytes(target.dependencies) == Self.bytes(["Base"] + names.filter { $0 != target.name }))
            }
        }
    }

    @Test("module roll-ups are by name in NFC bytes, whichever order the targets come in")
    func rollupsByNFCBytes() {
        let targets = Self.pairTexts.map { name in
            TargetSummary(name: name, type: "library", isTest: false, path: "Sources/" + name, files: [])
        }
        let input = RollupInput(
            records: [],
            types: [],
            files: [],
            declarations: [],
            tests: [],
            findings: FindingTally(findings: [], tools: []),
            effectsCollected: false,
            laws: [],
            properties: nil,
            clones: nil
        )

        for listed in [targets, targets.reversed()] {
            let modules = RollupBuilder.rollups(targets: listed, input: input).filter { $0.scope == .module }
            #expect(Self.bytes(modules.map(\.name)) == Self.bytes(Self.pairTexts))
        }
    }

    @Test("a scan lists its targets and their roll-ups by name in NFC bytes, whichever order SwiftPM lists them in")
    func scanTargetsByNFCBytes() throws {
        let names = Self.pairTexts
        let described = names.map { name in
            DescribedTarget(
                name: name,
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/" + name,
                sources: ["A.swift"]
            )
        }
        let files = Dictionary(uniqueKeysWithValues: names.map { ("Sources/\($0)/A.swift", "func probe() { }\n") })

        for listed in [described, described.reversed()] {
            let package = try TemporaryPackage(files, targets: listed)
            defer { package.remove() }

            let report = try package.scan(tools: .nowhere)

            #expect(Self.bytes(report.targets.map(\.name)) == Self.bytes(names))
            let modules = report.rollups.filter { $0.scope == .module }
            #expect(Self.bytes(modules.map(\.name)) == Self.bytes(names))
        }
    }
}
