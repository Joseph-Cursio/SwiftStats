//
//  CrossCheckFactsGen+Spellings.swift
//  SwiftStatsCoreTests
//
//  One key in two spellings in `CrossCheckFactsGen` (M7b, design §6.2,
//  erratum E14): `Core.Écho` in NFC beside the NFD one of `namedTypes`. One
//  draw can hold both: two USRs, as a scan gives for two such types, and
//  syntax edges and rows in either spelling. The syntax side has one type
//  for both, as SwiftCodeMetrics' names are `String`s, in NFD when both are
//  drawn. Most items that name such a key are made from facts of one
//  spelling, so the order of the facts doesn't show in them. Sometimes both
//  USRs therefore name one drawn type, and one item merges the two rows.
//
//  A container's description has two spellings too. Every row without an
//  owner comes twice, from extensions of two outside types whose names
//  differ in their spelling alone, so one referrer merges them. The first
//  spelling in code point order is the NFD one of `Écho`, read last, and
//  the NFC one of `Ång`, read first: neither a form nor a place in the
//  facts gives it. The second row has the first one's place and mask, which
//  is synthetic: the two extensions of a scan don't share a place. They are
//  alike so that no draw is spent on them and nothing but the spelling
//  tells the two apart.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// `Core.Écho` in NFC.
    static let respelledTypes = [CrossCheckSamples.nominal("Core", "\u{C9}cho")]
    /// The place in the pool of `Core.Écho` in NFD.
    static let decomposedPlace = 21
    /// The places in the pool of `Core.Écho` in NFD and in NFC.
    static let spelledPlaces = [decomposedPlace, drawnTypes.count - respelledTypes.count]
    /// How often both spellings have an index row to one drawn type.
    static let mergedSpellingsRate: Float = 0.15

    /// The label of an item naming a type whose key the facts hold in two
    /// spellings, whose choice is design erratum E14's.
    static let twoSpellings = "an item's key held in two spellings"
    /// The label of an index-only edge merged from rows that spell its key
    /// in two ways, so that their order could choose the spelling.
    static let mergedSpellings = "an edge merged from rows of two spellings"
    /// The label of an index-only referrer merged from rows that spell its
    /// container in two ways.
    static let mergedContainers = "a referrer merged from containers of two spellings"
    /// Every label of this file.
    static let spellingLabels = [twoSpellings, mergedSpellings, mergedContainers]

    /// A row from each spelling to one drawn type, or none.
    static let spelledRows = zip(Gen.bool(mergedSpellingsRate), Gen<Int>.value(in: drawnTypes.indices))
        .map { isDrawn, target in
            (isDrawn ? spelledPlaces : []).map { place in
                let sameTarget = pool[place].module == pool[target].module
                return ownRow(from: place, to: target, reference: .plain, sameTarget: sameTarget)
            }
        }

    /// The outside types `Core` extends, each in two spellings: `Écho` in NFC
    /// and in NFD, and `Ång` in NFC and with the Angstrom sign.
    static let outsideNames = [["\u{C9}cho", "E\u{301}cho"], ["\u{C5}ng", "\u{212B}ng"]]

    /// The descriptions of `Core`'s extensions of the outside type numbered
    /// `number`, one for each spelling of its name.
    static func containerSpellings(number: Int) -> [String?] {
        outsideNames[number].map { "type:Core|\($0)|" }
    }

    /// The spelling labels `facts` reach, given the reference's `items`.
    static func spellingLabels(of facts: CrossCheckReference.Facts, items: [CrossCheckReference.Item]) -> Set<String> {
        let held = Dictionary(grouping: CrossCheckReference.holders(facts).map(\.parts), by: \.self)
        let respelled = Set(held.filter { areSpelledAlike($0.value) == false }.keys)
        let rows = facts.typeEdges.filter { $0.mask & CrossCheckReference.Mask.edge != 0 }
            .compactMap { row in row.source.map { $0.parts + row.target.parts } }
        let merged = Set(Dictionary(grouping: rows, by: \.self).filter { areSpelledAlike($0.value) == false }.keys)
        let listed = items.filter { $0.family == .edges && $0.side == .index }.map(\.key)
        let containers = facts.typeEdges.filter { $0.mask & CrossCheckReference.Mask.sameTarget != 0 }
            .compactMap { row in row.container.map { row.target.parts + [$0] } }
        let respelledContainers = Set(
            Dictionary(grouping: containers, by: \.self).filter { areSpelledAlike($0.value) == false }.keys
        )
        let referrers = items.filter { $0.family == .referrers && $0.side == .index }.map(\.key)
        return Set([
            respelled.isDisjoint(with: items.flatMap(endpoints)) ? nil : twoSpellings,
            merged.isDisjoint(with: listed) ? nil : mergedSpellings,
            respelledContainers.isDisjoint(with: referrers) ? nil : mergedContainers
        ].compactMap(\.self))
    }

    /// Whether `keys`, which are equal, are the same scalars.
    private static func areSpelledAlike(_ keys: [[String]]) -> Bool {
        keys.allSatisfy { CrossCheckListing.areSpelledAlike($0, keys[0]) }
    }
}
