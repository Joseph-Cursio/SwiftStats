//
//  NFC.swift
//  SwiftStatsCore
//
//  Unicode's canonical composition (NFC) as SwiftStats computes it, for
//  every path it stores and every text it compares in NFC (decided
//  2026-12-08): the standard library's, the one `String`'s `==` and
//  hashing read texts by, so two texts are `==` exactly when their NFC
//  bytes are the same. Foundation's `precomposedStringWithCanonicalMapping`
//  isn't used: on macOS 27.2.1 it leaves a Hangul syllable followed by a
//  final jamo uncomposed (`"\u{AC00}\u{11A8}"` stays two scalars, while
//  NFC is `"\u{AC01}"`), and some letters Unicode 16 added (Todhri's
//  `"\u{105D2}\u{307}"` stays apart from U+105C9), so a text could be `==`
//  to another and still sort apart from it. Python's `unicodedata`, which
//  the checkers use, agrees with the standard library when both follow
//  the same Unicode version: Python 3.14 follows Unicode 16, and an older
//  Python leaves Unicode 16's letters apart. The standard library spells
//  its NFC `_nfcCodeUnits`, an underscored API, so `NFCTests` pins what
//  it gives.
//  The order here is that of NFC's UTF-8 bytes, which is Unicode scalar
//  order on NFC: where `String <` was consistent it orders the same way,
//  and it also orders a text that begins another spelled otherwise.
//

/// Unicode's canonical composition, and the order of its UTF-8 bytes.
enum NFC {
    /// The smallest byte that isn't ASCII.
    private static let firstNonASCII: UInt8 = 0x80

    /// `text`'s NFC. ASCII is its own NFC, so ASCII text is kept as it
    /// is, saving the normalisation where texts are sorted. The bytes are
    /// copied into the string as they are: Foundation's
    /// `String(bytes:encoding:)` drops a leading U+FEFF, which a name may
    /// begin with.
    static func normalized(_ text: String) -> String {
        guard isASCII(text) == false else {
            return text
        }
        let units = text._nfcCodeUnits
        return String(unsafeUninitializedCapacity: units.count) { buffer in
            buffer.initialize(fromContentsOf: units)
        }
    }

    /// The UTF-8 bytes of `text`'s NFC.
    static func bytes(_ text: String) -> [UInt8] {
        isASCII(text) ? Array(text.utf8) : text._nfcCodeUnits
    }

    /// Whether `lhs`'s NFC comes before `rhs`'s, by their UTF-8 bytes. Two
    /// texts that are `==` come neither before the other, and one whose
    /// NFC begins the other's comes first, however each is spelled.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        if isASCII(lhs), isASCII(rhs) {
            return lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
        }
        return bytes(lhs).lexicographicallyPrecedes(bytes(rhs))
    }

    /// Whether every byte of `text` is ASCII.
    private static func isASCII(_ text: String) -> Bool {
        text.utf8.allSatisfy { $0 < firstNonASCII }
    }
}
