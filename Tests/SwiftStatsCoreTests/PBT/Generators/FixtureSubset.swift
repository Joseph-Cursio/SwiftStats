//
//  FixtureSubset.swift
//  SwiftStatsCoreTests
//
//  Which M7 identities `CrossCheckPBT.fixtureSubsetsStayClassified` drops
//  from the Coupling fixture's T1 facts (M7b, design §9.4, T11): a share
//  (a tenth, three tenths or six tenths) and a draw per key place, taken
//  round when the facts hold more keys than draws; the key at place `i`
//  of the facts' keys, in code point order, is dropped when its draw is
//  under the share. Drawn up front, since the keys are known only once
//  the fixture is scanned.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// A share of the fixture's keys to drop, and the draws that pick them.
struct FixtureSubset: Sendable, CustomTestStringConvertible {
    /// A tenth, in hundredths.
    static let tenth = 10
    /// Three tenths.
    static let threeTenths = 30
    /// Six tenths.
    static let sixTenths = 60
    /// The shares, in hundredths.
    static let shares = [tenth, threeTenths, sixTenths]
    /// The draws' range, in hundredths.
    static let hundredths = 100
    /// How many draws are made: more than the fixture's keys.
    static let drawCount = 512
    /// The generator.
    static let drawn = zip(
        Pick.element(of: shares),
        Gen<Int>.value(in: 0..<hundredths).array(of: drawCount)
    )
    .map { share, draws in Self(share: share, draws: draws) }

    /// The share, in hundredths.
    let share: Int
    /// A draw in 0..<100 per key place.
    let draws: [Int]

    /// The share and how many of the first hundred places drop.
    var testDescription: String {
        "share \(share)%, dropping places \(draws.prefix(100).indices.filter { draws[$0] < share })"
    }

    /// `key`'s parts.
    static func parts(_ key: CrossCheckKey) -> [String] {
        [key.module, key.typePath, key.typeFile, key.kindClass.rawValue]
    }

    /// Whether `lhs` comes before `rhs`: their parts in code point order, and
    /// then the functions they are local to, which tell apart the fixture's two
    /// `Collector`s. Without those the two would come in a set's order.
    static func precedes(_ lhs: CrossCheckKey, _ rhs: CrossCheckKey) -> Bool {
        (parts(lhs) + [lhs.localTo]).lexicographicallyPrecedes(parts(rhs) + [rhs.localTo]) { first, second in
            first.unicodeScalars.lexicographicallyPrecedes(second.unicodeScalars)
        }
    }

    /// The keys of `keys` this subset drops, by their places in code
    /// point order.
    func dropped(from keys: Set<CrossCheckKey>) -> Set<CrossCheckKey> {
        let ordered = keys.sorted(by: Self.precedes)
        return Set(ordered.indices.filter { draws[$0 % draws.count] < share }.map { ordered[$0] })
    }
}
