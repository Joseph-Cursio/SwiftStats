//
//  CrossCheckOrderKeyTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `CrossCheckOrderKey` (M7b PBT round 2, design §4.1: a
//  reference agrees with the fixture or a hand-worked input before it
//  judges the product). Each hand-worked list is written out in the order
//  §6.7's words give it, with every later part of the order pointing the
//  other way, so that a rule left out or read in another place puts two of
//  its entries the wrong way round; and the Coupling fixture's T1 block is
//  in the model's order throughout. `+Blocks` has two hand-built blocks.
//

@testable import SwiftStatsCore
import Testing

/// The order reference agrees with hand-worked lists and the fixture's
/// block (design D12: a reference has examples of its own).
@Suite("Cross-check order key")
struct CrossCheckOrderKeyTests {
    /// §6.3's table, read off row by row.
    private static let rows: [CrossCheckKind] = [
        .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared, .crossModuleCycle,
        .crossModule, .systemModule, .reexport, .testScope, .extensionPlacement, .nestingFamily,
        .localTypePlacement, .qualifierReference, .signatureExpression, .attributeName, .ownerlessReferrer,
        .nestedFunctionCall, .localTypeConstructor, .labels, .inferredReceiver, .implicitMemberCase,
        .overloadMerge, .receiverSplit, .typealiasExpansion, .callableValue, .implicitOnly, .unindexedSymbol,
        .unclassified
    ]

    /// Expects `keys` strictly ascending, every pair of them compared both
    /// ways, and each equal to itself alone.
    private static func expectAscending(
        _ keys: [CrossCheckOrderKey],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for (place, key) in keys.enumerated() {
            for (other, second) in keys.enumerated() {
                #expect((key < second) == (place < other), "\(place) and \(other)", sourceLocation: sourceLocation)
                #expect((key == second) == (place == other), "\(place) and \(other)", sourceLocation: sourceLocation)
            }
        }
    }

    /// Expects the items of `details`, all `unclassified`, strictly
    /// ascending.
    private static func expectAscending(
        _ details: [CrossCheckItem.Detail],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let items = details.map { CrossCheckItem(kind: .unclassified, detail: $0) }
        expectAscending(items.map(CrossCheckOrderKey.init), sourceLocation: sourceLocation)
    }

    @Test("families come in §6.6's order, before the kind, which comes in §6.3's, before the side and the key")
    func familyKindSide() {
        let alpha = Self.endpoint("Alpha", "Ant")
        let items = [
            CrossCheckItem(kind: .unclassified, detail: Self.pair("Zed", "Zed", files: 1)),
            CrossCheckItem(kind: .unindexedSymbol, detail: Self.value("Yard", "instability")),
            CrossCheckItem(kind: .implicitOnly, detail: Self.edge(Self.endpoint("Xray", "Xenon"), alpha, at: .missing)),
            CrossCheckItem(
                kind: .ownerlessReferrer,
                detail: Self.container(to: Self.endpoint("Wing", "Wasp"), from: "free()", at: .missing)
            ),
            CrossCheckItem(kind: .crossModuleCycle, detail: Self.cycle([Self.endpoint("Vale", "Vole"), alpha])),
            CrossCheckItem(kind: .buildConfiguration, detail: Self.testModule("Alpha"))
        ]
        Self.expectAscending(items.map(CrossCheckOrderKey.init))

        let sides = [
            CrossCheckItem(kind: .pluginTarget, detail: Self.syntaxPair("Zed", "Zed")),
            CrossCheckItem(kind: .crossModule, detail: Self.pair("Mid", "Mid", files: 1)),
            CrossCheckItem(kind: .crossModule, detail: Self.syntaxPair("Alpha", "Alpha"))
        ]
        Self.expectAscending(sides.map(CrossCheckOrderKey.init))
    }

    @Test("the kinds are §6.3's 28 rows, then unclassified, whatever the keys")
    func kinds() {
        #expect(CrossCheckOrderKey.kindOrder == Self.rows.map(\.rawValue))
        #expect(CrossCheckOrderKey.kindOrder == CrossCheckReference.Kind.listOrder.map(\.rawValue))
        #expect(Set(CrossCheckOrderKey.kindOrder) == Set(CrossCheckKind.allCases.map(\.rawValue)))
        let items = Self.rows.enumerated().map { row, kind in
            CrossCheckItem(kind: kind, detail: Self.testModule("M\(Self.rows.count * 2 - row)"))
        }
        Self.expectAscending(items.map(CrossCheckOrderKey.init))
    }

    @Test("a pair is ordered by from, then to; a module value by module, then §6.6's values; a test module by name")
    func modules() {
        Self.expectAscending([
            Self.pair("Core", "Zed", files: 1), Self.pair("Core2", "Alpha", files: 1),
            Self.pair("Core2", "Beta", files: 1)
        ])
        Self.expectAscending([Self.syntaxPair("Core", "Zed"), Self.syntaxPair("Ext", "Alpha")])
        Self.expectAscending([
            Self.value("Core", "ceAll"), Self.value("Core", "cePackage"), Self.value("Core", "caDirect"),
            Self.value("Core", "caTests"), Self.value("Core", "instability"), Self.value("Ext", "ceAll")
        ])
        Self.expectAscending([Self.testModule("ATests"), Self.testModule("BTests")])
    }

    @Test("an endpoint is ordered by module, path, file, kind class, then localTo, none of it first")
    func endpoints() {
        let ordered = [
            Self.endpoint("Core", "Zed", file: "Z.swift", kindClass: .nominal, localTo: "Z"),
            Self.endpoint("Ext", "Ant", file: "Z.swift", kindClass: .nominal, localTo: "Z"),
            Self.endpoint("Ext", "Bee", file: "", kindClass: .nominal, localTo: "Z"),
            Self.endpoint("Ext", "Bee", file: "A.swift", kindClass: .group, localTo: "Z"),
            Self.endpoint("Ext", "Bee", file: "A.swift", kindClass: .nominal, localTo: nil),
            Self.endpoint("Ext", "Bee", file: "A.swift", kindClass: .nominal, localTo: "A"),
            Self.endpoint("Ext", "Bee", file: "A.swift", kindClass: .nominal, localTo: "B")
        ]
        Self.expectAscending(ordered.map(CrossCheckOrderKey.init(endpoint:)))
        let last = Self.endpoint("Zed", "Zed")
        Self.expectAscending(ordered.map { Self.edge($0, last, at: .missing) })
        Self.expectAscending(ordered.map { Self.edge(last, $0, at: .missing) })
        Self.expectAscending(ordered.map { Self.syntaxEdge($0, last, at: .missing) })
        Self.expectAscending(ordered.map { Self.referrer(to: last, from: $0, at: .missing) })
    }

    @Test("an edge is ordered by from, then to; a referrer by to, then from or the container")
    func edgesAndReferrers() {
        let ant = Self.endpoint("Core", "Ant")
        let bee = Self.endpoint("Core", "Bee")
        Self.expectAscending([Self.edge(ant, bee, at: .missing), Self.edge(bee, ant, at: .missing)])
        Self.expectAscending([Self.syntaxEdge(ant, bee, at: .missing), Self.syntaxEdge(bee, ant, at: .missing)])
        Self.expectAscending([
            CrossCheckItem.Detail.syntaxReferrer(.init(target: ant, source: bee)),
            CrossCheckItem.Detail.syntaxReferrer(.init(target: bee, source: ant))
        ])
        Self.expectAscending([
            Self.container(to: ant, from: "Boot.swift", at: .missing),
            Self.container(to: ant, from: "Core", at: .missing),
            Self.referrer(to: ant, from: ant, at: .missing),
            Self.referrer(to: ant, from: bee, at: .missing),
            Self.container(to: ant, from: "free()", at: .missing),
            Self.container(to: bee, from: "Boot.swift", at: .missing),
            Self.referrer(to: bee, from: ant, at: .missing)
        ])
    }

    @Test("a cycle is ordered by its first member, its size as a number, then every member, however they are listed")
    func cycles() {
        let ant = Self.endpoint("Core", "Ant")
        let bee = Self.endpoint("Core", "Bee")
        let cat = Self.endpoint("Core", "Cat")
        let dog = Self.endpoint("Core", "Dog")
        let apes = (1...9).map { Self.endpoint("Core", "Ape\($0)") }
        let ordered = [[dog, ant], [cat, bee, ant], [ant, dog, bee], [ant] + apes, [bee, cat]]
        Self.expectAscending(ordered.map { Self.cycle($0) })
        Self.expectAscending(ordered.map(CrossCheckOrderKey.init(cycle:)))
        #expect(CrossCheckOrderKey(cycle: [cat, bee, ant]) == CrossCheckOrderKey(cycle: [ant, bee, cat]))
    }

    @Test("texts are ordered by their NFC, and two spellings of one by their scalars before the next text is read")
    func texts() {
        Self.expectAscending([
            Self.pair("Fable", "Zed", files: 1), Self.pair("E\u{301}cho", "Zed", files: 1),
            Self.pair("\u{C9}cho", "Alpha", files: 1), Self.pair("E\u{301}chos", "Alpha", files: 1)
        ])
        Self.expectAscending([Self.testModule("E\u{301}cho"), Self.testModule("\u{C9}cho")])
        for pair in NFCPairs.pairs {
            Self.expectAscending([Self.testModule(pair.first), Self.testModule(pair.second)])
        }
    }

    @Test("of two unlike elements a number comes first and a null last")
    func unlikeElements() {
        let ordered: [CrossCheckOrderKey.Part] = [.number(9), .text("1"), .absent]
        for (place, part) in ordered.enumerated() {
            for (other, second) in ordered.enumerated() {
                #expect(CrossCheckOrderKey.Part.precedes(part, second) == (place < other))
                #expect((part == second) == (place == other))
            }
        }
    }

    @Test("the position comes after the whole key: file, line and column, numbers by value and a missing one last")
    func positions() {
        let ant = Self.endpoint("Core", "Ant")
        let bee = Self.endpoint("Core", "Bee")
        let places = [
            Place(file: "F.swift", line: 9, column: 9), Place(file: "E\u{301}.swift", line: 2, column: 10),
            Place(file: "E\u{301}.swift", line: 10, column: 2), Place(file: "E\u{301}.swift", line: 10, column: 10),
            Place(file: "E\u{301}.swift", line: 10, column: nil), Place(file: "E\u{301}.swift", line: nil, column: 1),
            Place(file: nil, line: 1, column: 1)
        ]
        let first = Place(file: "A.swift", line: 1, column: 1)
        Self.expectAscending(places.map { Self.edge(ant, bee, at: $0) } + [Self.edge(bee, ant, at: first)])
        Self.expectAscending(places.map { Self.container(to: ant, from: "free()", at: $0) })
        Self.expectAscending([
            Self.syntaxEdge(ant, bee, at: Place(file: "F.swift", line: 10, column: nil)),
            Self.syntaxEdge(ant, bee, at: Place(file: "\u{C9}.swift", line: 9, column: nil)),
            Self.syntaxEdge(ant, bee, at: Place(file: "\u{C9}.swift", line: 10, column: nil)),
            Self.syntaxEdge(ant, bee, at: .missing)
        ])
        Self.expectAscending([
            Self.container(to: ant, from: "Core", at: places[0]),
            Self.referrer(to: ant, from: ant, at: first)
        ])
    }

    @Test("items that differ in no part of the order have equal keys")
    func ties() {
        let ant = Self.endpoint("Core", "Ant")
        let shared = CrossCheckEndpoint(
            module: "Core", typePath: "Ant", typeFile: "", kindClass: .nominal, localTo: nil, sharedBy: 2
        )
        let pairs = [1, 2].map { CrossCheckItem(kind: .reexport, detail: Self.pair("Core", "Ext", files: $0)) }
        let edges = [ant, shared].map { CrossCheckItem(kind: .identityShared, detail: Self.edge($0, $0, at: .missing)) }
        #expect(CrossCheckOrderKey(pairs[0]) == CrossCheckOrderKey(pairs[1]))
        #expect((CrossCheckOrderKey(pairs[0]) < CrossCheckOrderKey(pairs[1])) == false)
        #expect(CrossCheckOrderKey(edges[0]) == CrossCheckOrderKey(edges[1]))
    }

    @Test("countsBySide is ordered by kind, then family, then side, a null side last")
    func counts() {
        let ordered = [
            CrossCheckCount(kind: .pluginTarget, family: .testModules, side: .syntax, count: 9),
            CrossCheckCount(kind: .crossModule, family: .modulePairs, side: .syntax, count: 8),
            CrossCheckCount(kind: .crossModule, family: .moduleValues, side: .index, count: 7),
            CrossCheckCount(kind: .crossModule, family: .moduleValues, side: .syntax, count: 6),
            CrossCheckCount(kind: .crossModule, family: .moduleValues, side: nil, count: 5),
            CrossCheckCount(kind: .crossModule, family: .cycles, side: .index, count: 4),
            CrossCheckCount(kind: .reexport, family: .modulePairs, side: .index, count: 3)
        ]
        Self.expectAscending(ordered.map(CrossCheckOrderKey.init(count:)))
    }

    @Test("the Coupling fixture's T1 items, counts by side, cycle members and overlapping cycles are in this order")
    func fixture() async throws {
        var report: CrossCheckReport?
        try await CouplingFixtureScan.indexed().run { _, outcome in
            report = outcome.report.syntaxCoupling?.crossCheck
        }
        let block = try #require(report)

        #expect(Set(block.items.map(\.family)) == Set(CrossCheckFamily.allCases))
        Self.expectAscending(block.items.map(CrossCheckOrderKey.init))
        #expect(block.countsBySide.isEmpty == false)
        Self.expectAscending(block.countsBySide.map(CrossCheckOrderKey.init(count:)))
        for case .cycle(let cycle, _) in block.items.map(\.detail) {
            Self.expectAscending(cycle.overlapping.map(CrossCheckOrderKey.init(cycle:)))
            for members in [cycle.members] + cycle.overlapping {
                Self.expectAscending(members.map(CrossCheckOrderKey.init(endpoint:)))
            }
        }
    }
}
