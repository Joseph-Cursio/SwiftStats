//
//  IndexVariant.swift
//  SwiftStatsCoreTests
//
//  An edited copy of a recorded fixture's index for `TypeEdgeMaskPBT`
//  (M7b, design §9.4): the M7 Index or the Coupling fixture's recording,
//  with a few of its reference occurrences dropped (alone, or with every
//  reference to their symbol) or their implicit role
//  toggled. Picks are drawn up front, since the occurrences are known only
//  once the recording is read: the reference occurrences of symbols the
//  recording defines (the package's) are listed by record name, then
//  place in the record, and a pick is taken modulo their count.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// A fixture and edits of its recorded reference occurrences.
struct IndexVariant: Sendable, CustomTestStringConvertible {
    /// What an edit does to its occurrence.
    enum Action: String, CaseIterable, Sendable {
        /// Drops it.
        case drop
        /// Toggles its implicit role.
        case toggleImplicit
        /// Drops every reference occurrence of its symbol, in every
        /// record, which drops a row more often than one occurrence does.
        case dropSymbol
    }

    /// One edit.
    struct Edit: Sendable {
        /// Its occurrence's place, taken modulo the reference count.
        let pick: Int
        /// What it does.
        let action: Action
    }

    /// The fixtures, by place.
    static let fixtures: [RecordedFixture] = [.index, .coupling]
    /// How many edits are drawn: none to twelve.
    static let editCount = 0...12
    /// The largest pick.
    static let largestPick = 1 << 20
    /// The generator.
    static let drawn = zip(
        Gen<Int>.value(in: 0..<fixtures.count),
        zip(Gen<Int>.value(in: 0...largestPick), Pick.element(of: Action.allCases))
            .map { pick, action in Edit(pick: pick, action: action) }
            .array(of: editCount)
    )
    .map { fixture, edits in Self(fixture: fixture, edits: edits) }

    /// The fixture's place in `fixtures`.
    let fixture: Int
    /// The edits.
    let edits: [Edit]

    /// The fixture and the edits.
    var testDescription: String {
        "\(Self.fixtures[fixture]): " + edits.map { "\($0.action) \($0.pick)" }.joined(separator: ", ")
    }

    /// The reference occurrences of symbols `source` defines, by record
    /// name, then place.
    static func references(in source: RecordedIndexSource) -> [IndexPlace] {
        let defined = Set(source.records.values.flatMap { record in
            record.occurrences.filter { $0.roles & IndexSymbolKind.Role.definition != 0 }.map(\.usr)
        })
        return source.records.keys.sorted().flatMap { name in
            (source.records[name]?.occurrences ?? []).enumerated().filter { _, occurrence in
                occurrence.roles & IndexSymbolKind.Role.reference != 0 && defined.contains(occurrence.usr)
            }
            .map { place, _ in IndexPlace(record: name, index: place) }
        }
    }

    /// `source` with the edits made: each edit's occurrence among its
    /// reference occurrences of symbols it defines (record name, then
    /// place), dropped or with its
    /// implicit role toggled; two edits of one occurrence both apply, a
    /// drop winning.
    func applied(to source: RecordedIndexSource) -> RecordedIndexSource {
        let names = source.records.keys.sorted()
        let places = Self.references(in: source)
        guard places.isEmpty == false else {
            return source
        }
        var dropped: Set<String> = []
        var droppedSymbols: Set<SpelledName> = []
        var toggled: Set<String> = []
        for edit in edits {
            let chosen = places[edit.pick % places.count]
            let key = "\(chosen.record)#\(chosen.index)"
            switch edit.action {
            case .drop:
                dropped.insert(key)

            case .toggleImplicit:
                toggled.formSymmetricDifference([key])

            case .dropSymbol:
                if let usr = chosen.occurrence(in: source)?.usr {
                    droppedSymbols.insert(usr)
                }
            }
        }
        let records = names.compactMap { name -> IndexRecordFact? in
            guard let record = source.records[name] else {
                return nil
            }
            let occurrences = record.occurrences.enumerated().compactMap { place, occurrence -> IndexOccurrenceFact? in
                let key = "\(name)#\(place)"
                let symbol = occurrence.roles & IndexSymbolKind.Role.reference != 0
                    && droppedSymbols.contains(occurrence.usr)
                guard dropped.contains(key) == false, symbol == false else {
                    return nil
                }
                return toggled.contains(key) ? occurrence.togglingImplicit() : occurrence
            }
            return IndexRecordFact(name: name, file: record.file, occurrences: occurrences)
        }
        return RecordedIndexSource(units: Array(source.units.values), records: records)
    }
}
