//
//  KeyFormDraft.swift
//  SwiftStatsCoreTests
//
//  A function key as `KeyForm` reads it (PRD §6.1, §6.6 rule 2): one to
//  four segments joined by ` / `, each a declaration, maybe a sibling's
//  number ` #k`, then maybe a file part ` @ <file>` naming the file under
//  test or a decoy whose name extends it (`F` and `Fx12`), or two parts
//  naming the file, each part followed by a collision's location
//  `:L[:C]` or not; a segment with no file part may end in a location.
//  The expected forms come from the draft, by `KeyForm`'s doc comments:
//  each part naming the whole file goes, with the location right after
//  it (or is replaced, the location still dropped); from the first such
//  part on, the location ending each later segment goes too (B11), even
//  after a decoy; before it, decoys and their locations stay (decided
//  2026-12-01: `F` is no part of ` @ Fx12`).
//

import Testing

/// A function key drafted by its file parts.
struct KeyFormDraft: Sendable, CustomTestStringConvertible {
    /// The file parts a segment holds.
    enum Parts: Sendable {
        /// None.
        case noFile
        /// One naming the file under test.
        case own
        /// One naming a decoy file whose name extends it.
        case decoy
        /// Two naming the file under test, the first followed by a
        /// location, so each names the whole file.
        case twice
    }

    /// One segment of the key.
    struct Segment: Sendable {
        /// The declaration.
        let declaration: String
        /// The sibling's number, or nil.
        let ordinal: Int?
        /// The file parts.
        let parts: Parts
        /// The location after the first file part, or ending the segment
        /// when it has none: up to two numbers.
        let location: [Int]
        /// The location after a second file part: up to two numbers.
        let secondLocation: [Int]
    }

    /// The file under test.
    static let file = "F"
    /// A file whose name extends it.
    static let decoy = "Fx12"
    /// The marker before a file part.
    static let fileMarker = " @ "
    /// The separator between segments.
    static let segmentSeparator = " / "
    /// The file part `replacingFileSegments` writes in the property.
    static let replacement = " @ B"

    /// The segments, outermost first.
    let segments: [Segment]

    /// The key.
    var key: String {
        segments.map { segment in
            var text = segment.declaration + (segment.ordinal.map { " #\($0)" } ?? "")
            switch segment.parts {
            case .noFile:
                text += Self.location(segment.location)

            case .own:
                text += Self.fileMarker + Self.file + Self.location(segment.location)

            case .decoy:
                text += Self.fileMarker + Self.decoy + Self.location(segment.location)

            case .twice:
                text += Self.fileMarker + Self.file + Self.location(segment.location)
                text += Self.fileMarker + Self.file + Self.location(segment.secondLocation)
            }
            return text
        }
        .joined(separator: Self.segmentSeparator)
    }

    /// Whether the key names the whole file under test.
    var hasOwnPart: Bool {
        segments.contains { segment in
            switch segment.parts {
            case .own, .twice:
                return true

            case .noFile, .decoy:
                return false
            }
        }
    }

    /// The key as text and Swift literal, in ASCII.
    var testDescription: String {
        PBTTrace.ascii("key \(key.debugDescription)")
    }

    /// `numbers` written as a collision's location, `:L[:C]`.
    static func location(_ numbers: [Int]) -> String {
        numbers.map { ":\($0)" }.joined()
    }

    /// The key with each part naming the file under test written as
    /// `replacement`, the location after it dropped, and, from the first
    /// such part on, the location ending each later segment dropped.
    func expected(replacement: String) -> String {
        var isPastFile = false
        return segments.map { segment in
            var text = segment.declaration + (segment.ordinal.map { " #\($0)" } ?? "")
            switch segment.parts {
            case .noFile:
                text += isPastFile ? "" : Self.location(segment.location)

            case .own:
                text += replacement
                isPastFile = true

            case .decoy:
                text += Self.fileMarker + Self.decoy + (isPastFile ? "" : Self.location(segment.location))

            case .twice:
                text += replacement + replacement
                isPastFile = true
            }
            return text
        }
        .joined(separator: Self.segmentSeparator)
    }
}
