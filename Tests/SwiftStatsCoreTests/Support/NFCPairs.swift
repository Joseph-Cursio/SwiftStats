//
//  NFCPairs.swift
//  SwiftStatsCoreTests
//
//  Two pairs of texts that `String <` gets wrong, each in the order of
//  their NFC bytes (decided 2026-12-08): a text whose NFC begins another's
//  but is spelled otherwise (`"cafe\u{301}"` and `"caf\u{E9}s"`, which
//  `String <` puts neither before the other), and conjoining jamo whose
//  NFC begins a syllable's text (`"\u{1100}\u{1161}"` and `"\u{AC00}zf"`,
//  which `String <` puts the wrong way round). Examples sort or pick from
//  both listings of each pair.
//

/// Pairs of texts in NFC-byte order, each one `String <` gets wrong.
enum NFCPairs {
    /// The pairs, the first of each first in NFC-byte order.
    static let pairs = [
        (first: "cafe\u{301}", second: "caf\u{E9}s"),
        (first: "\u{1100}\u{1161}", second: "\u{AC00}zf")
    ]
}
