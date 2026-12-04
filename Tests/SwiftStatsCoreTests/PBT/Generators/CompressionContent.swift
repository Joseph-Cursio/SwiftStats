//
//  CompressionContent.swift
//  SwiftStatsCoreTests
//
//  What the bytes of a drawn report are, for the compression properties:
//  noise from a seed, which DEFLATE can't shrink, so the deflated bytes
//  are as long as the report and cross a page where it does; or a short
//  pattern repeated, which deflates to a few bytes, so one small input
//  inflates to many pages. The bytes are built from the drawn seed or
//  pattern, never drawn one by one, so a report of four pages costs one
//  draw and shrinks as a whole (toward seed 0, toward a pattern of one
//  byte). A pattern shrunk to nothing reads as a single zero byte (the
//  engine's array shrink may drop elements, design D7).
//

import Foundation
import Testing

/// The bytes a drawn report holds, built from a seed or a pattern.
enum CompressionContent: Sendable, CustomTestStringConvertible {
    /// Noise from a SplitMix64 stream started at the seed.
    case noise(seed: UInt64)
    /// The pattern repeated, cut to the report's length.
    case pattern([UInt8])

    /// SplitMix64's increment (forced: the generator's published constant).
    static let golden: UInt64 = 0x9E37_79B9_7F4A_7C15
    /// SplitMix64's first multiplier (forced, as above).
    static let firstMultiplier: UInt64 = 0xBF58_476D_1CE4_E5B9
    /// SplitMix64's second multiplier (forced, as above).
    static let secondMultiplier: UInt64 = 0x94D0_49BB_1331_11EB
    /// SplitMix64's first shift (forced, as above).
    static let firstShift: UInt64 = 30
    /// SplitMix64's second shift (forced, as above).
    static let secondShift: UInt64 = 27
    /// SplitMix64's third shift (forced, as above).
    static let thirdShift: UInt64 = 31
    /// The radix a failure report writes bytes in.
    static let hexRadix = 16

    /// The content, as a failure report shows it: the seed, or the pattern
    /// in hexadecimal.
    var testDescription: String {
        switch self {
        case .noise(let seed):
            "noise from seed \(seed)"
        case .pattern(let pattern):
            "pattern [\(Self.hex(pattern))]"
        }
    }

    /// `bytes` in hexadecimal, separated by spaces.
    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String($0, radix: hexRadix) }.joined(separator: " ")
    }

    /// `count` bytes of SplitMix64 output started at `seed`, each word's
    /// bytes least significant first.
    static func noise(count: Int, seed: UInt64) -> Data {
        var bytes = Data(capacity: count + MemoryLayout<UInt64>.size)
        var state = seed
        while bytes.count < count {
            state &+= golden
            var mixed = state
            mixed = (mixed ^ (mixed >> firstShift)) &* firstMultiplier
            mixed = (mixed ^ (mixed >> secondShift)) &* secondMultiplier
            mixed ^= mixed >> thirdShift
            withUnsafeBytes(of: mixed.littleEndian) { bytes.append(contentsOf: $0) }
        }
        return bytes.prefix(count)
    }

    /// The first `count` bytes of the content.
    func bytes(count: Int) -> Data {
        guard count > 0 else {
            return Data()
        }
        switch self {
        case .noise(let seed):
            return Self.noise(count: count, seed: seed)
        case .pattern(let pattern):
            var bytes = Data(pattern.isEmpty ? [0] : pattern)
            while bytes.count < count {
                bytes.append(bytes)
            }
            return bytes.prefix(count)
        }
    }
}
