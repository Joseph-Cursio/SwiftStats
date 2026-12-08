//
//  CompressionReadCase.swift
//  SwiftStatsCoreTests
//
//  The totality property's input (P12.1): bytes and a length to inflate
//  them at. Bytes drawn at random are almost never DEFLATE (about 4 in
//  1,000 of up to 40 bytes decode, measured), so most inputs instead start
//  from a short report's deflated bytes, left intact, with junk after them,
//  cut short or with one bit flipped, and the length is often the report's
//  own. Then `inflate` returns often enough for the law on what it returns
//  to be checked, and the damaged streams reach the decoder's refusals.
//  The damage needs the deflated bytes, so the case holds the report and
//  the damage, and the test deflates the report in its own body.
//

import Foundation
import Testing

/// Bytes to inflate and the length to inflate them at.
struct CompressionReadCase: Sendable, CustomTestStringConvertible {
    /// Where the bytes come from.
    enum Source: Sendable, CustomTestStringConvertible {
        /// These bytes, as drawn.
        case bytes([UInt8])
        /// The deflated bytes of a report, damaged.
        case stream(size: Int, content: CompressionContent, damage: Damage)

        /// The source, as a failure report shows it.
        var testDescription: String {
            switch self {
            case .bytes(let bytes):
                "bytes [\(CompressionContent.hex(bytes))]"
            case let .stream(size, content, damage):
                "\(size) bytes of \(content.testDescription), deflated, \(damage.testDescription)"
            }
        }
    }

    /// What is done to a report's deflated bytes.
    enum Damage: Sendable, CustomTestStringConvertible {
        /// The bit numbered `bit` modulo 8 of the byte at `index` modulo
        /// the bytes' count, flipped.
        case flip(index: Int, bit: Int)
        /// Nothing.
        case intact
        /// These bytes appended.
        case junk([UInt8])
        /// Cut to `count` modulo the bytes' count, so at least one byte is
        /// lost.
        case truncated(count: Int)

        /// The damage, as a failure report shows it.
        var testDescription: String {
            switch self {
            case let .flip(index, bit):
                "bit \(bit) of byte \(index) flipped"
            case .intact:
                "intact"
            case .junk(let junk):
                "with \(junk.count) junk bytes after it"
            case .truncated(let count):
                "cut to \(count) bytes"
            }
        }

        /// `deflated` with the damage done.
        func apply(to deflated: Data) -> Data {
            guard deflated.isEmpty == false else {
                return deflated
            }
            var bytes = Data(deflated)
            switch self {
            case let .flip(index, bit):
                bytes[index % bytes.count] ^= UInt8(1) << (bit % UInt8.bitWidth)
            case .intact:
                break
            case .junk(let junk):
                bytes.append(contentsOf: junk)
            case .truncated(let count):
                bytes = bytes.prefix(count % bytes.count)
            }
            return bytes
        }
    }

    /// How the length relates to the source's own: a report's length for
    /// a stream, the bytes' count for drawn bytes.
    enum Length: Sendable, CustomTestStringConvertible {
        /// The source's own length.
        case exact
        /// `Int.max`.
        case highest
        /// `Int.min`.
        case lowest
        /// The source's own length plus the amount, which may be negative.
        case offBy(Int)
        /// This length, whatever the source.
        case value(Int)

        /// The length, as a failure report shows it.
        var testDescription: String {
            switch self {
            case .exact:
                "its own length"
            case .highest:
                "Int.max"
            case .lowest:
                "Int.min"
            case .offBy(let amount):
                "its own length \(amount < 0 ? "-" : "+") \(amount.magnitude)"
            case .value(let value):
                "\(value)"
            }
        }
    }

    /// Where the bytes come from.
    let source: Source
    /// The length to inflate them at.
    let length: Length

    /// The report to deflate: a stream's report, or no bytes for drawn
    /// bytes, which don't use it.
    var report: Data {
        guard case let .stream(size, content, _) = source else {
            return Data()
        }
        return content.bytes(count: size)
    }

    /// The source's own length: a stream's report's, or the drawn bytes'.
    var ownLength: Int {
        switch source {
        case .bytes(let bytes):
            bytes.count
        case .stream(let size, _, _):
            size
        }
    }

    /// The length to inflate at.
    var lengthRead: Int {
        switch length {
        case .exact:
            ownLength
        case .highest:
            Int.max
        case .lowest:
            Int.min
        case .offBy(let amount):
            ownLength + amount
        case .value(let value):
            value
        }
    }

    /// The case, as a failure report shows it.
    var testDescription: String {
        "\(source.testDescription), read at \(lengthRead) (\(length.testDescription))"
    }

    /// The bytes to inflate, given `deflated`, the report's deflated
    /// bytes: the drawn bytes, or `deflated` damaged. Either is a `Data`
    /// indexed from 0, never a slice, as the store's rows give them; the
    /// round trip's `sliceReadsBack` example covers a slice.
    func bytes(deflated: Data) -> Data {
        switch source {
        case .bytes(let bytes):
            Data(bytes)
        case let .stream(_, _, damage):
            damage.apply(to: deflated)
        }
    }
}
