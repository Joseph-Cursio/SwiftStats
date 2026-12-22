//
//  SpelledName.swift
//  SwiftStatsCore
//
//  A name told apart from others by its bytes, as Swift tells names apart:
//  `É` written as one scalar and `E` with a combining accent are two
//  names, which `String`'s `==` reads as equal (issue 77). For the sets
//  and dictionaries law detection looks names up in.
//

/// A name, equal to another spelled with the same bytes only.
struct SpelledName: Hashable, Sendable {
    /// The name.
    let text: String

    /// The name `text`.
    init(_ text: String) {
        self.text = text
    }

    /// Whether the two are spelled with the same bytes.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.text.utf8.elementsEqual(rhs.text.utf8)
    }

    /// Whether `lhs` lists before `rhs`: in NFC by their bytes, then, for
    /// two spellings of one text, in code point order.
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        if NFC.precedes(lhs.text, rhs.text) {
            return true
        }
        return NFC.precedes(rhs.text, lhs.text) == false && CodePointOrder.precedes(lhs.text, rhs.text)
    }

    /// Hashes the bytes.
    func hash(into hasher: inout Hasher) {
        hasher.combine(Array(text.utf8))
    }
}
