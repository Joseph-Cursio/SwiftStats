//
//  TypePairing.swift
//  SwiftStatsCore
//
//  Pairs two snapshots' syntax types (M7b, design §8.2) by their full
//  identity: target, path, file when file-scoped, kind class and the
//  enclosing record's key for a local type (design §3.6). Identities are
//  unique within a snapshot, so the pairing is one to one; a type whose
//  identity is on one side only was added or removed. Types are never
//  paired by their ordinals, which hold within one snapshot only.
//

/// Pairs syntax types across two snapshots.
enum TypePairing {
    /// The types of `old` and `new` paired by identity, each list in
    /// identity order (code points).
    static func pair(_ old: [SyntaxTypeValues], _ new: [SyntaxTypeValues]) -> Pairing<SyntaxTypeValues> {
        let olds = Dictionary(old.map { ($0.identity, $0) }) { first, _ in first }
        let news = Dictionary(new.map { ($0.identity, $0) }) { first, _ in first }
        let ordered = { (types: [SyntaxTypeValues]) in
            types.sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) }
        }
        return Pairing(
            pairs: ordered(new.filter { olds[$0.identity] != nil }).compactMap { newer in
                olds[newer.identity].map { ($0, newer) }
            },
            unmatchedOld: ordered(old.filter { news[$0.identity] == nil }),
            unmatchedNew: ordered(new.filter { olds[$0.identity] == nil })
        )
    }
}
