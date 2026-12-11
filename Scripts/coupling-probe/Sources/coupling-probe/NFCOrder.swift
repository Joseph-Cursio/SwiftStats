//
//  NFCOrder.swift
//  coupling-probe
//
//  The two orders the probe sorts by (M7b design, the ordering rule): NFC
//  bytes for file lists (C14), and Unicode scalars for target names, with
//  scalars breaking a tie between canonically equal texts.
//

import Foundation

/// Text orders, written here from the design's words.
enum NFCOrder {
    /// The text in Unicode normalisation form C.
    static func nfc(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
    }

    /// Whether `lhs` sorts before `rhs` by their NFC UTF-8 bytes, Unicode
    /// scalars breaking a tie.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(nfc(lhs).utf8)
        let right = Array(nfc(rhs).utf8)
        guard left == right else {
            return left.lexicographicallyPrecedes(right)
        }
        return scalarsPrecede(lhs, rhs)
    }

    /// Whether `lhs` sorts before `rhs` by Unicode scalars.
    static func scalarsPrecede(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.map(\.value).lexicographicallyPrecedes(rhs.unicodeScalars.map(\.value))
    }
}
