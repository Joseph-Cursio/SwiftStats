//
//  DiffPair.swift
//  SwiftStatsCoreTests
//
//  Pairs of Samples the diff's symmetry is checked over (P12.7, decided
//  with U7: the body-hash match needs more than one stripped line on both
//  sides, so matching no longer depends on which snapshot is older): a
//  function removed (the shapes package's helper, the fixture's
//  `neverCalled()`); a two-line body renamed, matched by its body hash,
//  and a one-line body renamed, added and removed; the same with the index
//  compared, matched by USR; a one-line body renamed and laid out over
//  four lines, matched neither way (B19 matched it one way); a matched
//  function's metrics and the test bundles changed; two libraries sharing
//  a test but little else; every block against the T1 blocks alone on one library; and two
//  packages SwiftStats can't compare at all.
//

import Testing

/// Two Samples diffed both ways.
struct DiffPair: Sendable, CustomTestStringConvertible {
    /// Every pair.
    static let all = [
        Self(older: .shapesCoverage, newer: .shapesWithoutHelper),
        Self(older: .fixtureMutation, newer: .fixtureWithoutNeverCalled),
        Self(older: .indexCarry, newer: .indexCarryRenamed),
        Self(older: .indexCarryIdentified, newer: .indexCarryRenamedIdentified),
        Self(older: .shapesCoverage, newer: .shapesReflowed),
        Self(older: .shapesCoverage, newer: .shapesGrown),
        Self(older: .libraryT1, newer: .indexCarry),
        Self(older: .everyBlock, newer: .libraryT1),
        Self(older: .shapesCoverage, newer: .fixtureMutation)
    ]

    /// The sample diffed as the older snapshot first.
    let older: DiffSample
    /// The sample diffed as the newer snapshot first.
    let newer: DiffSample

    /// The pair, as a test case's name shows it.
    var testDescription: String {
        "\(older.rawValue) and \(newer.rawValue)"
    }
}
