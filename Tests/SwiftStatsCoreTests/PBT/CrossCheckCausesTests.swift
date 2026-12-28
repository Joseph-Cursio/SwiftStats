//
//  CrossCheckCausesTests.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckCauses` and `CrossCheckWorld` on hand-worked worlds (M7b PBT
//  round 2): the items each entry must give are written out. The
//  cross-check itself is never called here: these tests are about what is
//  expected of it.
//
//  An expected item is a line `<family> <side> <key>: <kind>`, as
//  `CrossCheckSlot` describes itself, a module value's side being `both`.
//

@testable import SwiftStatsCore
import Testing

/// The planted causes' own tests.
@Suite("Cross-check: planted causes")
struct CrossCheckCausesTests {
    /// One entry at one site of the sample, with its items.
    struct Example: Sendable, CustomTestStringConvertible {
        /// The entry's name.
        let entry: String
        /// The site's two names, with ` > ` between them.
        let site: String
        /// Its items.
        let items: [String]

        /// The entry and its site.
        var testDescription: String {
            "\(entry) at \(site)"
        }

        /// Its site. A cause about one type changes the second.
        var planted: CrossCheckSite {
            let names = site.split(separator: ">").map { $0.trimmingPrefix(" ") }
            let first = String(names[0].last == " " ? names[0].dropLast() : names[0])
            return CrossCheckSite(from: first, into: names.count > 1 ? String(names[1]) : "", end: .into)
        }

        /// The example of `entry` at `site`, with `items`.
        init(_ entry: String, _ site: String, _ items: [String]) {
            self.entry = entry
            self.site = site
            self.items = items
        }
    }

    /// Every example.
    static let examples: [Example] = [
        moduleExamples, edgeExamples, endExamples, placementExamples, enclosingExamples, cycleExamples, localExamples,
        localNameExamples
    ].flatMap(\.self)

    /// The items of `world`, a line each, sorted.
    static func lines(_ world: CrossCheckWorld) -> [String] {
        world.items.map { "\($0.key): \($0.value.rawValue)" }.sorted()
    }

    /// The entry named `name`.
    static func cause(_ name: String) -> CrossCheckCause? {
        CrossCheckCauses.all.first { $0.name == name }
    }

    /// Every entry gives exactly the items worked out by hand, at a site
    /// that is one of its place's.
    @Test("an entry gives exactly the items worked out by hand", arguments: examples)
    func entryGivesItsItems(_ example: Example) {
        let world = CrossCheckWorld.sample
        let site = example.planted
        guard let cause = Self.cause(example.entry) else {
            Issue.record("no entry \(example.entry)")
            return
        }
        #expect(site.holds(cause.place, in: world))
        let changed = cause.planted(in: world, at: site)
        #expect(Self.lines(changed) == example.items.sorted())
        #expect(changed.unaccounted.isEmpty)
    }

    /// The sample has no item, and its agreements are its sizes.
    @Test("the sample world has no item, and its agreements are its sizes")
    func sampleHasNoItem() {
        let world = CrossCheckWorld.sample
        #expect(world.items.isEmpty)
        #expect(world.agreements == [.modulePairs: 6, .moduleValues: 25, .edges: 5, .referrers: 5, .cycles: 1])
        #expect(world.excluded == [1, 1])
        #expect(world.syntaxValues(of: "Core", from: world.syntaxPairs) == [
            "ceAll": 1, "cePackage": 0, "caDirect": 2, "caTests": 1, "instability": 0
        ])
        #expect(world.syntaxValues(of: "Gen", from: world.syntaxPairs) == [
            "ceAll": 0, "cePackage": 0, "caDirect": 0, "caTests": 0
        ])
    }

    /// The examples cover every entry, and their items every kind M7b can
    /// produce (§6.6 lists the seven it can't).
    @Test("the examples cover every entry, and every kind that can be produced")
    func examplesCoverTheCatalogue() {
        let names = CrossCheckCauses.all.map(\.name)
        #expect(Set(names).count == names.count)
        #expect(Set(Self.examples.map(\.entry)) == Set(names))
        let absent: Set = [
            "nestedFunctionCall", "localTypeConstructor", "labels", "overloadMerge", "receiverSplit", "callableValue",
            "unindexedSymbol"
        ]
        let listed = CrossCheckWorld.listOrder.map(\.rawValue)
        #expect(Set(listed) == Set(CrossCheckKind.allCases.map(\.rawValue)))
        #expect(Set(listed).count == listed.count)
        let given = Set(Self.examples.flatMap(\.items).compactMap { $0.split(separator: " ").last.map(String.init) })
        #expect(given == Set(listed).subtracting(absent))
    }
}
