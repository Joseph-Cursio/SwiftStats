//
//  CodePointOrder.swift
//  SwiftStatsCore
//
//  The order the index area uses wherever an order decides a result (M7,
//  design §4: the first five test referrers, the numbering of USR type
//  cycles; also the join's earliest definition and first getter, the
//  newest of two units, and the order records are read in): strings
//  compared by their Unicode scalars, one by one, as Python's `sorted()`
//  orders the independent checker's figures. `String`'s own `<` compares
//  canonical forms, so a decomposed name would sort apart. A comparator
//  that guards with it tells texts apart by their scalars too
//  (`unicodeScalars.elementsEqual`), not with `String`'s `==`. Lists that
//  only list compare in NFC by their bytes instead (`NFC`).
//

/// Code point order on strings and on lists of them.
enum CodePointOrder {
    /// Whether `lhs` comes before `rhs` in code point order.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
    }

    /// Whether `lhs` comes before `rhs`, compared element by element in
    /// code point order, a shorter prefix first.
    static func precedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs) { precedes($0, $1) }
    }
}
