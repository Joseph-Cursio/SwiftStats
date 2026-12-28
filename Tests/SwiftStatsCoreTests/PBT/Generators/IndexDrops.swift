//
//  IndexDrops.swift
//  SwiftStatsCoreTests
//
//  Reference occurrences dropped from a recording.
//

@testable import SwiftStatsCore

/// The occurrences a drop-only variant takes out of a recording.
struct IndexDrops: Sendable {
    /// Their places.
    let places: Set<IndexPlace>
    /// The symbols of which every occurrence was asked to go.
    let symbols: Set<SpelledName>
    /// How many extensions' heads were asked for and kept.
    let skippedHeads: Int

    /// `source` without them.
    func applied(to source: RecordedIndexSource) -> RecordedIndexSource {
        let records = source.records.keys.sorted().compactMap { source.records[$0] }.map { record in
            let kept = record.occurrences.enumerated().filter { index, _ in
                places.contains(IndexPlace(record: record.name, index: index)) == false
            }
            return IndexRecordFact(name: record.name, file: record.file, occurrences: kept.map(\.element))
        }
        return RecordedIndexSource(units: Array(source.units.values), records: records)
    }
}
