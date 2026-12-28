import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What `CrossCheckWorldGen.renameCases` draws (M7b PBT round 2): from a
/// fixed seed, a thousand cases have each label an exact number of times;
/// what the property's runs must reach comes often enough; and every rename
/// gives each name one new one that nothing else has.
@Suite("Cross-check rename generator")
struct CrossCheckRenameGenTests {
    /// How many draws the census counts.
    private static let drawCount = 1_000
    /// In how many of 50,000 draws, from another seed than the census's, the
    /// label comes that the property requires and that comes least often: an
    /// item across modules of which one is renamed.
    private static let leastShown = 1_561
    /// The census: how many of the draws have each label.
    private static let census: [String: Int] = [
        "a new name past ASCII": 482,
        "a renamed module": 862,
        "a renamed module in an item across modules": 29,
        "a renamed nested path": 708,
        "a world with a cause": 751,
        "an edge of two families, one name beginning the other": 29,
        "an edge of two families, their names alike but for case": 37,
        "an import of a module renamed with a leading underscore": 121,
        "group cycles": 343,
        "group edges": 246,
        "group locals": 250,
        "group modules": 161,
        "reach every": 277,
        "reach half": 308,
        "reach modules": 288,
        "reach nested": 127,
        "two names in another order": 999
    ]

    /// The census draws. Throws when one is dropped.
    private static func draws() throws -> [CrossCheckRenameCase] {
        var generator = Xoshiro(seed: (1, 2, 3, 4))
        return try (0..<drawCount).map { _ in try CrossCheckWorldGen.renameCases.run(using: &generator, limit: 0) }
    }

    /// The new names are apart from each other, the fixed modules' and the
    /// marks a test target's name has, and there is one for every name.
    @Test("no two new names are the same, and none is a module's that keeps its name")
    func freshNamesAreApart() {
        let pools = [CrossCheckWorldGen.freshNames, CrossCheckWorldGen.caseNames] + CrossCheckWorldGen.kinNames

        for names in pools {
            #expect(Set(names).count == names.count)
            #expect(names.count >= CrossCheckWorldGen.namePicks)
            #expect(CrossCheckWorldGen.fixedModules.isDisjoint(with: names))
            #expect(names.allSatisfy { $0.contains("Test") == false && $0.contains(".") == false })
        }
        #expect(Set(CrossCheckWorldGen.caseNames.map { $0.lowercased() }).count == 1)
        #expect(pools[0].contains { $0.precomposedStringWithCanonicalMapping.utf8.count != $0.utf8.count })
    }

    /// Whether the property has runs enough is asked of the rate, since the
    /// census is one sample. The census only has to agree that no required
    /// label is rarer.
    @Test("1,000 draws have each label exactly so often, and the required ones often enough")
    func labelsAreCounted() throws {
        var counts: [String: Int] = [:]
        for label in try Self.draws().flatMap(CrossCheckWorldGen.labels) {
            counts[label, default: 0] += 1
        }
        let table = counts.sorted { $0.key < $1.key }.map { "\"\($0.key)\": \($0.value)" }.joined(separator: ",\n")

        #expect(counts == Self.census, "counts:\n\(table)")
        #expect(CrossCheckWorldGenTests.clears(Self.leastShown, runs: CrossCheckWorldPBT.renameRuns))
        let floor = CrossCheckWorldGenTests.leastCount(Self.leastShown, in: Self.drawCount)
        for label in CrossCheckWorldPBT.renameAntecedents {
            #expect(Double(counts[label, default: 0]) >= floor, "\(label)")
        }
    }

    /// Every name in a world's facts has a number of its own, the renamed
    /// ones get names the world didn't have, and undoing the rename gives the
    /// facts back.
    @Test("a rename gives each name a new one of its own, and can be undone")
    func renamesCanBeUndone() throws {
        for drawn in try Self.draws() {
            let facts = drawn.planting.world.facts
            let names = CrossCheckWorldGen.moduleNames(facts) + CrossCheckWorldGen.typeNames(facts)
            let fresh = Set(drawn.map.names.values)
            let undo = CrossCheckRenameMap(
                names: Dictionary(uniqueKeysWithValues: drawn.map.names.map { ($0.value, $0.key) })
            )
            let renamed = drawn.map.facts(facts)
            let back = undo.facts(renamed)

            #expect(Set(names).count == names.count && names.count <= CrossCheckWorldGen.namePicks)
            #expect(fresh.count == drawn.map.names.count && fresh.isDisjoint(with: names))
            #expect(drawn.map.names.isEmpty == false)
            #expect(CrossCheckReadingPBT.readingFailures(back, facts).isEmpty, "\(drawn.testDescription)")
            let locals = CrossCheckReadingPBT.localFailures(back.localTypes, facts.localTypes.byUSR)
            #expect(locals.isEmpty, "\(drawn.testDescription)")
        }
    }
}
