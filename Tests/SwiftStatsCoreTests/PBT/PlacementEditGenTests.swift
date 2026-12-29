import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the placement generator draws (test design D14): from a fixed seed,
/// a thousand lists of joined records reach each class of owner and child
/// an exact number of times; no two children of one owner start at one
/// position; and the walked base's functions have the parameter kinds the
/// draws say, no two the same. The counts hold under this engine's
/// generator code; a change to a rate in `PlacementEditGen` redraws them.
@Suite("Placement edit generator")
struct PlacementEditGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The thousand draws.
    private static func drawn() throws -> [PlacementEdit] {
        var random = seeded
        return try (0..<draws).map { _ in try PlacementEditGen.drawn.run(using: &random, limit: attempts) }
    }

    @Test("a thousand lists reach each class of owner and child an exact number of times")
    func census() throws {
        var counts: [String: Int] = [:]
        for edit in try Self.drawn() {
            for label in PlacementEditGen.labels(of: edit) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a carrier in a module without coupling": 116,
            "a first carrier listed after another": 106,
            "a first child that carries nothing": 216,
            "a joined subscript with a carrier": 115,
            "a nested function in a first carrier's place": 122,
            "a subscript with no carrier": 398,
            "a subscript with several carriers": 283,
            "an owner that is no subscript, with a carrier": 172,
            "two first carriers on one line": 106
        ])
    }

    @Test("each record is listed once, at its place, and no two children of an owner share a position")
    func recordsAreListedOnce() throws {
        for edit in try Self.drawn() {
            let joined = edit.joined
            let count = edit.owners.map { $0.children.count + 1 }.reduce(0, +)

            #expect(edit.places.sorted() == Array(0..<count))
            #expect(joined.records.count == count)
            #expect(joined.matches.count == count)
            for (owner, model) in zip(edit.owners, edit.modelOwners) {
                let key = joined.records[model.place].key
                let children = joined.records.filter { $0.parentKey == key }
                let starts = Set(owner.children.map { SourcePosition(line: $0.line, column: $0.column) })

                #expect(joined.records[model.place].parentKey == nil)
                #expect((joined.matches[model.place] != nil) == owner.isJoined)
                #expect(starts.count == owner.children.count)
                #expect(Set(children.map(\.range.start)) == starts)
            }
        }
    }

    @Test("the base's functions have the parameter kinds the draws say, each its own, and its getter none")
    func baseHasTheKinds() {
        let modules = PlacementEdit.Base().syntax.modules
        let counts = modules.map { module in
            module.analysis.functions.map { $0.parameters.map(FunctionCouplingMapper.parameters) }
        }

        #expect(modules.map(\.hasCoupling) == [true, false])
        #expect(counts == Array(repeating: PlacementEdit.kinds + [nil], count: modules.count))
        #expect(Set(PlacementEdit.kinds).count == PlacementEdit.functions.count)
        #expect(PlacementEdit.kinds.contains(nil) == false)
    }
}
