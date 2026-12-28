//
//  IndexDropTable.swift
//  SwiftStatsCoreTests
//
//  What each reference of a recorded fixture gives its row, read once, so
//  that what a drop does to the rows can be told without walking the edited
//  recording again (M7b, design §5.2): a walk takes tens of milliseconds, and
//  the census draws a thousand variants. The pairs and bits are
//  `TypeEdgeMaskModel`'s, whose container comes from the product. That is an
//  exception to the rule that a label doesn't: a recorded reference says
//  whose it is only through the resolver's steps, which M7 tests on their
//  own. So the table labels a draw and never judges one, and a container the
//  product gets wrong would show in no label. A place counts for a row while
//  one of the records holding its occurrence keeps it.
//

@testable import SwiftStatsCore

/// The rows a fixture's references give, reference by reference.
struct IndexDropTable {
    /// One reference.
    struct Entry {
        /// The places the recording holds it at.
        let places: Set<IndexPlace>
        /// The row it counts for.
        let pair: TypeEdgeMaskModel.Pair
        /// What it is there: one of `TypeEdgeMaskPBT.classBits`.
        let bits: TypeEdgeMask
    }

    /// An occurrence in its file.
    private struct Key: Hashable {
        /// The file, as the scan names it.
        let file: String
        /// The occurrence.
        let occurrence: IndexOccurrenceFact
    }

    /// The label of a draw that loses a row.
    static let losesRow = "a row is lost"
    /// The label of a draw that clears a bit of a row it keeps.
    static let clearsBit = "a bit is cleared"
    /// The label of a draw that drops a whole type with a row that was
    /// nothing but mentions of it.
    static let dropsMentionRow = "a dropped type has a row of mentions alone"
    /// The label of a draw that drops a whole type and leaves a row that
    /// mentioned it.
    static let outlivesMention = "a dropped type's mention row outlives it"

    /// The references that count.
    let entries: [Entry]
    /// The rows of the unedited recording, by their class bits.
    let rows: [TypeEdgeMaskModel.Pair: TypeEdgeMask]

    /// The table of `harness`'s recording, whose coupling's input is
    /// `input`.
    init(_ harness: TypeEdgeVariantHarness, input: ReferenceGraph.Input) {
        var places: [Key: Set<IndexPlace>] = [:]
        let files = Set(input.facts.references.map(\.file))
        for record in harness.source.records.values {
            for file in files where record.file.hasSuffix("/" + file) {
                for (index, occurrence) in record.occurrences.enumerated() {
                    places[Key(file: file, occurrence: occurrence), default: []]
                        .insert(IndexPlace(record: record.name, index: index))
                }
            }
        }
        entries = TypeEdgeMaskModel.references(input).map { reference in
            let key = Key(file: reference.located.file, occurrence: reference.located.occurrence)
            return Entry(
                places: places[key] ?? [],
                pair: reference.pair,
                bits: reference.bits.intersection(TypeEdgeMaskPBT.classBits)
            )
        }
        rows = Self.rows(of: entries)
    }

    /// The rows `entries` give, by their class bits.
    private static func rows(of entries: [Entry]) -> [TypeEdgeMaskModel.Pair: TypeEdgeMask] {
        entries.reduce(into: [:]) { rows, entry in rows[entry.pair, default: []].formUnion(entry.bits) }
    }

    /// The rows left without `drops`, by their class bits.
    func rows(without drops: IndexDrops) -> [TypeEdgeMaskModel.Pair: TypeEdgeMask] {
        Self.rows(of: entries.filter { $0.places.isSubset(of: drops.places) == false })
    }

    /// The labels `drops` falls under.
    func labels(_ drops: IndexDrops) -> [String] {
        let left = rows(without: drops)
        let symbols = Set(drops.symbols.map(\.text))
        let mentioned = rows.filter { symbols.contains($0.key.referenced) && $0.value.contains(.typeMention) }
        let found = [
            (Self.losesRow, rows.keys.contains { left[$0] == nil }),
            (Self.clearsBit, left.contains { pair, bits in rows[pair] != bits }),
            (Self.dropsMentionRow, mentioned.contains { $0.value == .typeMention }),
            (Self.outlivesMention, mentioned.contains { $0.value != .typeMention && left[$0.key] != nil })
        ]
        return found.filter(\.1).map(\.0)
    }
}
