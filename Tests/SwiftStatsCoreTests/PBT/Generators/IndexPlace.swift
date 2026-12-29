//
//  IndexPlace.swift
//  SwiftStatsCoreTests
//
//  Where an occurrence stands in a recording.
//

@testable import SwiftStatsCore

/// An occurrence's place in a recorded index.
struct IndexPlace: Hashable, Sendable {
    /// The record's name.
    let record: String
    /// Its place in the record, from 0.
    let index: Int

    /// The occurrence there in `source`.
    func occurrence(in source: RecordedIndexSource) -> IndexOccurrenceFact? {
        guard let held = source.records[record]?.occurrences, held.indices.contains(index) else {
            return nil
        }
        return held[index]
    }
}
