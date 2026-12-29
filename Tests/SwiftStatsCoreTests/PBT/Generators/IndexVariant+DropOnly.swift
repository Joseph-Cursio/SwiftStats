//
//  IndexVariant+DropOnly.swift
//  SwiftStatsCoreTests
//
//  Edits of a recorded fixture that only drop reference occurrences, for
//  `TypeEdgeMaskPBT.droppingOccurrencesOnlyRemoves` (M7b, design §5.1): one
//  to twelve, each one occurrence or every one of its symbol, the second
//  twice as often, since it loses a row more often. An extension's head, an
//  occurrence with an `extendedBy` relation, is never dropped, by either
//  action, but counted as skipped: it says whose the extension's members
//  are and, since the rule's v3, what is nested in what, so dropping one
//  adds rows (it did in 92 of `IndexDropGenTests`' 1,000 draws with heads
//  dropped too).
//

import PropertyBased
@testable import SwiftStatsCore

extension IndexVariant {
    /// How many edits a drop-only variant has.
    static let dropCount = 1...12
    /// What an edit of one does, by weight.
    static let dropActions: [Action] = [.drop, .dropSymbol, .dropSymbol]
    /// The generator of variants that only drop.
    static let dropOnly = zip(
        Gen<Int>.value(in: 0..<fixtures.count),
        zip(Gen<Int>.value(in: 0...largestPick), Pick.element(of: dropActions))
            .map { pick, action in Edit(pick: pick, action: action) }
            .array(of: dropCount)
    )
    .map { fixture, edits in Self(fixture: fixture, edits: edits) }

    /// What the edits drop from `source`, extensions' heads kept when
    /// `keepsHeads`.
    func drops(from source: RecordedIndexSource, keepsHeads: Bool) -> IndexDrops {
        let references = Self.references(in: source)
        guard references.isEmpty == false else {
            return IndexDrops(places: [], symbols: [], skippedHeads: 0)
        }
        var chosen: Set<IndexPlace> = []
        var symbols: Set<SpelledName> = []
        for edit in edits {
            let place = references[edit.pick % references.count]
            if edit.action == .dropSymbol, let usr = place.occurrence(in: source)?.usr {
                symbols.insert(usr)
            } else {
                chosen.insert(place)
            }
        }
        let wanted = references.filter { place in
            chosen.contains(place) || place.occurrence(in: source).map { symbols.contains($0.usr) } ?? false
        }
        let heads = wanted.filter { $0.occurrence(in: source)?.isExtensionHead ?? false }
        return IndexDrops(
            places: Set(wanted).subtracting(keepsHeads ? heads : []),
            symbols: symbols,
            skippedHeads: keepsHeads ? heads.count : 0
        )
    }
}

extension IndexOccurrenceFact {
    /// Whether it is the type an extension's head names.
    var isExtensionHead: Bool {
        relations.contains { $0.roles & IndexSymbolKind.RelationRole.extendedBy != 0 }
    }
}
