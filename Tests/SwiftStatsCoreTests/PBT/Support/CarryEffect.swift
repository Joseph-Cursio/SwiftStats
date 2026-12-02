//
//  CarryEffect.swift
//  SwiftStatsCoreTests
//
//  What a compared perturbation of a carry's held snapshot or rescan
//  breaks, as the carry's refusal should name it (design §5.1): the place
//  of the failing check in that carry's order of checks, the key it names,
//  if any, and the words its reason uses for that field ("names no record
//  now"), with the place of that field among the fields a carry checks
//  for one key. An ignored perturbation has no effect. A carry checks its
//  state first, its keys in sorted order and each key's fields in order,
//  so the first effect is the one of least rank, then least key, then
//  least field; the reason names it when it holds its words and, between
//  backticks, its key. The reason's exact text isn't compared.
//

import Testing

/// What a compared perturbation breaks, and how a refusal names it.
struct CarryEffect: Hashable, Sendable, CustomTestStringConvertible {
    /// The place of the failing check in the carry's order of checks,
    /// from 0.
    let rank: Int
    /// The key the reason names, or nil for a check of the state.
    let key: String?
    /// What the reason says of the failing field.
    let words: String
    /// The place of the failing field among the fields the carry checks
    /// for one key, from 0 (the index carry checks a held key's file
    /// before its span, its family and its type); 0 where a check compares
    /// one field.
    var field = 0

    /// The rank, the key and the words, in ASCII.
    var testDescription: String {
        PBTTrace.ascii("check \(rank) (\(key.map { "`\($0)` " } ?? "")\(words))")
    }

    /// The effect a carry checking in order meets first among `effects`:
    /// the least rank, then the least key (Swift's `String` order, as keys
    /// are sorted), then the least field; nil when there is none.
    static func earliest(among effects: [Self]) -> Self? {
        effects.min { ($0.rank, $0.key ?? "", $0.field) < ($1.rank, $1.key ?? "", $1.field) }
    }

    /// Whether `reason` names this effect: it holds the words and, when
    /// there is a key, the key between backticks.
    func isNamed(by reason: String) -> Bool {
        reason.contains(words) && (key.map { reason.contains("`\($0)`") } ?? true)
    }
}
