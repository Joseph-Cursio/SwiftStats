//
//  SpelledName.swift
//  SwiftStatsCore
//
//  A name, or a symbol's USR, told apart from others by its bytes, as
//  Swift tells names apart: `É` written as one scalar and `E` with a
//  combining accent are two names, which `String`'s `==` reads as equal
//  (issue 77). An Objective-C USR (`c:@M@Core@objc(cs)Écho`) holds its name
//  as written, so two of those can be equal to a `String` too (issue 71).
//  For the sets and dictionaries law detection looks names up in, and
//  those the index's results are read into by USR.
//

import Foundation

/// A name or USR, equal to another spelled with the same bytes only.
struct SpelledName: Decodable, Hashable, Sendable {
    /// The name.
    let text: String

    /// The name `text`.
    init(_ text: String) {
        self.text = text
    }

    /// The name a decoder's string holds.
    init(from decoder: any Decoder) throws {
        text = try decoder.singleValueContainer().decode(String.self)
    }

    /// Whether the two are spelled with the same bytes, compared in place
    /// when each text holds them in one run: the index's sets and
    /// dictionaries compare USRs often.
    static func == (lhs: Self, rhs: Self) -> Bool {
        let inPlace = lhs.text.utf8.withContiguousStorageIfAvailable { left in
            rhs.text.utf8.withContiguousStorageIfAvailable { right -> Bool in
                guard left.count == right.count, let first = left.baseAddress, let second = right.baseAddress else {
                    return left.isEmpty && right.isEmpty
                }
                return memcmp(first, second, left.count) == 0
            }
        }
        if case let same?? = inPlace {
            return same
        }
        return lhs.text.utf8.elementsEqual(rhs.text.utf8)
    }

    /// Whether `lhs` lists before `rhs`: in NFC by their bytes, then, for
    /// two spellings of one text, in code point order.
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        if NFC.precedes(lhs.text, rhs.text) {
            return true
        }
        return NFC.precedes(rhs.text, lhs.text) == false && CodePointOrder.precedes(lhs.text, rhs.text)
    }

    /// Hashes the bytes, in place when the text holds them in one run.
    func hash(into hasher: inout Hasher) {
        let hashed: Void? = text.utf8.withContiguousStorageIfAvailable { bytes in
            hasher.combine(bytes.count)
            hasher.combine(bytes: UnsafeRawBufferPointer(bytes))
        }
        if hashed == nil {
            let bytes = Array(text.utf8)
            hasher.combine(bytes.count)
            bytes.withUnsafeBytes { hasher.combine(bytes: $0) }
        }
    }
}
