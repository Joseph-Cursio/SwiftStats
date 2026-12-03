//
//  KeyFormGen.swift
//  SwiftStatsCoreTests
//
//  Keys for the key form property (`KeyFormDraft`): one to four segments,
//  the first from a pool of whole declarations under the module, later
//  ones from a pool of nested ones; a sibling's number a quarter of the
//  time; no file part most often, else one naming the file, one naming
//  the decoy, or, about one key in ten, two naming the file; and a
//  location of up to two numbers after each part or ending a segment
//  with none. Every choice shrinks toward the first: one segment, no
//  number, no file part, no location.
//

import PropertyBased

/// Generators of keys drafted by their file parts.
enum KeyFormGen {
    /// The first segment's declarations, under the module.
    static let rootDeclarations = ["Lib::func f()", "Lib::T::init(x: Int)", "Lib::var p: Int { get }"]
    /// A nested segment's declarations.
    static let nestedDeclarations = ["func g()", "func h(_: Int) -> Int", "var q: Int { set }"]
    /// How many segments a key has.
    static let segmentCount = 1...4
    /// How many numbers a location has.
    static let locationCount = 0...2
    /// The numbers a location holds.
    static let locationNumbers = 1...99
    /// The sibling numbers.
    static let ordinals = 2...3
    /// The share of segments with a sibling's number.
    static let ordinalRate: Float = 0.25
    /// Weight of a segment with no file part.
    static let noFileWeight = 3.0
    /// Weight of a segment with one part naming the file, and of one with
    /// a part naming the decoy.
    static let partWeight = 2.0
    /// Weight of a segment with two parts naming the file.
    static let twiceWeight = 0.3

    /// A location: up to two numbers.
    static let location = Gen<Int>.value(in: locationNumbers).array(of: locationCount)

    /// A segment's file parts: none most often, then one naming the file
    /// or the decoy, rarely two naming the file.
    static let parts = Gen.frequency(
        (noFileWeight, Gen.always(KeyFormDraft.Parts.noFile)),
        (partWeight, Gen.always(KeyFormDraft.Parts.own)),
        (partWeight, Gen.always(KeyFormDraft.Parts.decoy)),
        (twiceWeight, Gen.always(KeyFormDraft.Parts.twice))
    )

    /// A segment's decisions: its declaration's index, number, parts and
    /// locations.
    static let segment = zip(
        Gen<Int>.value(in: 0...(rootDeclarations.count - 1)),
        Gen<Int>.value(in: ordinals).optional(valueRate: ordinalRate),
        parts,
        location,
        Gen<Int>.value(in: locationNumbers).array(of: locationCount)
    )

    /// A key.
    static let keys = segment.array(of: segmentCount).map { decisions in
        KeyFormDraft(segments: decisions.indices.map { index in
            let (declaration, ordinal, segmentParts, segmentLocation, second) = decisions[index]
            let pool = index == 0 ? rootDeclarations : nestedDeclarations
            // The first of two parts naming the file needs a location after
            // it, or the second's marker follows it and neither names the
            // whole file: an empty one takes the declaration's index, plus one.
            let first = segmentParts == .twice && segmentLocation.isEmpty ? [declaration + 1] : segmentLocation
            return KeyFormDraft.Segment(
                declaration: pool[declaration % pool.count],
                ordinal: ordinal,
                parts: segmentParts,
                location: first,
                secondLocation: second
            )
        })
    }
}
