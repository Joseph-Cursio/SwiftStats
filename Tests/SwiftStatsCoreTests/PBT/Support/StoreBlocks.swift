//
//  StoreBlocks.swift
//  SwiftStatsCoreTests
//
//  The five collector blocks the store writes as rows and reads back as
//  the scan JSON holds them (PRD §9; M5 to M7): coverage, mutation
//  results, the T1 build, index and dead code, each absent when not saved.
//  The store round trip compares them by value and by their JSON bytes:
//  `String` equality is canonical equivalence, so a killer's decomposed é
//  read back precomposed would be equal and still not what was saved.
//  The normal form also compares their contents: their JSON with every
//  list sorted, so normalising may reorder a block, never change a value.
//

import Foundation
@testable import SwiftStatsCore

/// A scan's five collector blocks.
struct StoreBlocks: Equatable {
    /// The blocks' names, in the order of the fields.
    static let names = ["coverage", "mutation", "build", "index", "dead-code"]
    /// How `unordered` writes JSON: keys sorted, fragments allowed.
    private static let canonical: JSONSerialization.WritingOptions = [
        .sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes
    ]

    /// The coverage, or nil.
    let coverage: CoverageReport?
    /// The mutation results, or nil.
    let mutation: MutationReport?
    /// The T1 build's timings, or nil.
    let build: BuildReport?
    /// The index results, or nil.
    let index: IndexReport?
    /// The dead code, or nil.
    let deadCode: DeadCodeReport?

    /// Each block's JSON, its keys sorted, in the order of the fields;
    /// nil for a block that is absent or doesn't encode.
    var json: [Data?] {
        [
            Self.json(coverage),
            Self.json(mutation),
            Self.json(build),
            Self.json(index),
            Self.json(deadCode)
        ]
    }

    /// Each block's contents, in the order of the fields: its JSON with
    /// every list, at every depth, sorted by its elements' own JSON, so
    /// two blocks holding the same values with their lists in other orders
    /// have the same contents; nil for a block that is absent or doesn't
    /// encode.
    var contents: [Data?] {
        json.map { $0.flatMap(Self.unordered) }
    }

    /// The blocks `report` holds.
    init(_ report: ScanReport) {
        self.init(
            coverage: report.coverage,
            mutation: report.mutation,
            build: report.build,
            index: report.index,
            deadCode: report.deadCode
        )
    }

    /// The blocks `stored` read back.
    init(_ stored: StoredSnapshot) {
        self.init(
            coverage: stored.coverage?.report,
            mutation: stored.mutation?.report,
            build: stored.build?.report,
            index: stored.index?.report,
            deadCode: stored.deadCode?.report
        )
    }

    /// The blocks given. Fields are documented on their properties.
    init(
        coverage: CoverageReport?,
        mutation: MutationReport?,
        build: BuildReport?,
        index: IndexReport?,
        deadCode: DeadCodeReport?
    ) {
        self.coverage = coverage
        self.mutation = mutation
        self.build = build
        self.index = index
        self.deadCode = deadCode
    }

    /// `value`'s JSON, its keys sorted; nil when it is nil or doesn't
    /// encode.
    static func json(_ value: (some Encodable)?) -> Data? {
        guard let value else {
            return nil
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? encoder.encode(value)
    }

    /// `json` with every list sorted, as `contents` says, its keys sorted;
    /// nil when it doesn't parse.
    static func unordered(_ json: Data) -> Data? {
        guard let value = try? JSONSerialization.jsonObject(with: json, options: [.fragmentsAllowed]) else {
            return nil
        }
        return try? JSONSerialization.data(withJSONObject: sortingLists(value), options: canonical)
    }

    /// `value`, a parsed JSON value, with every list in it sorted by its
    /// elements' JSON, keys sorted.
    private static func sortingLists(_ value: Any) -> Any {
        if let list = value as? [Any] {
            let elements = list.map(sortingLists).map { element in
                (element, (try? JSONSerialization.data(withJSONObject: element, options: canonical)) ?? Data())
            }
            return elements.sorted { $0.1.lexicographicallyPrecedes($1.1) }.map(\.0)
        }
        if let object = value as? [String: Any] {
            return object.mapValues(sortingLists)
        }
        return value
    }

    /// Whether `other` holds the same blocks, by value and by JSON bytes.
    func isSame(as other: Self) -> Bool {
        self == other && json == other.json
    }
}
