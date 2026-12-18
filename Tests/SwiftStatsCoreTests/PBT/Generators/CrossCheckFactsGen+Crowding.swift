//
//  CrossCheckFactsGen+Crowding.swift
//  SwiftStatsCoreTests
//
//  Type records that start on one line in `CrossCheckFactsGen` (M7b, design
//  §3.2, §6.3 row 13, erratum E11). A syntax type stores its primary
//  record's file and line only, so the cross-check finds the record again
//  among those that start there, and the wrong one costs a local type its
//  owner. Two lines are crowded:
//  - `Fable`'s, which holds all of `Fable` and, in the initial value of its
//    static stored property, the local type `Mote`. Left of `Fable` sometimes
//    stands an extension of it, a local type of its name or another type of
//    its last name (`Shelf.Fable`), and its primary is still its own record.
//    Or right of it stands `Array.Element`, declared in `extension
//    Swift.Array`, whose record isn't named as its path: its last name alone
//    finds it, and must not find `Fable`'s.
//  - The two `Collector`s': the first ends before the second starts, and the
//    second holds `Leaf`. Both are local and of one path, so both read the
//    first one's record, in whatever order the records come, and `Leaf` has
//    no owner (a known limit, erratum E11): neither a `Collector` nor
//    `Beta`, whose method the second one is local to.
//  Each comes with its local type's edge to a drawn type and an index row
//  from the type that holds it, and for `Leaf` one from `Beta` too, so that
//  an edge item shows the owner. The records are put in their places in
//  `CrossCheckFactsGen+CrowdedRecords`, and the labels are in
//  `CrossCheckFactsGen+CrowdingLabels` and, for `Beta`'s row,
//  `CrossCheckFactsGen+OwnerLabels`.
//
//  Source that parses gives the records of each of these lines. They share
//  one `#if`, since a directive takes a line of its own. When `Fable` is off
//  the syntax side it has no record, as any type there, and the line then
//  holds only `Mote`'s and `Element`'s, which is synthetic; they still share
//  its `#if`. The index names `Element` as its record does,
//  `Swift.Array.Element`, so it then has no USR under its path. The type a
//  record left of `Fable`'s declares is left out, as if it were off both
//  sides: a local one would share `Fable`'s key, and `Fable`'s edges would
//  all be `identityShared`.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// What stands beside `Fable`'s record on its line.
    enum Neighbour: String, Sendable {
        /// Nothing.
        case absent
        /// An extension of `Fable`, left of it.
        case extensionBefore
        /// A local type named `Fable`, left of it.
        case localBefore
        /// Another type whose last name is `Fable`, left of it.
        case namesakeBefore
        /// `Array.Element`, its record named another way, right of it.
        case respelledAfter

        /// The name of the record left of `Fable`'s; nil when none is.
        var nameBefore: String? {
            switch self {
            case .absent, .respelledAfter:
                nil
            case .extensionBefore, .localBefore:
                pool[fablePlace].typePath
            case .namesakeBefore:
                fableNamesake
            }
        }
    }

    /// One draw of what stands on the two lines.
    struct Crowding: Sendable, CustomStringConvertible {
        /// What stands beside `Fable`.
        let neighbour: Neighbour
        /// The type `Mote` and `Fable` then name, an index into the pool.
        let target: Int
        /// Whether the `Collector`s have a record each; the second is then
        /// drawn too.
        let apart: Bool
        /// The type `Leaf` and the `Collector`s then name.
        let apartTarget: Int

        /// Both lines, as an input's description prints them.
        var description: String {
            "beside Fable \(neighbour.rawValue), Collectors apart \(apart)"
        }

        /// `Mote`'s and `Leaf`'s edges.
        var edges: [EdgeDraw] {
            (neighbour == .absent ? [] : [localEdge(motePair, into: target)])
                + (apart ? [localEdge(leafPair, into: apartTarget)] : [])
        }

        /// The rows of the types that hold them, plain mentions, and one of
        /// `Beta`, which uses a member.
        var rows: [RowDraw] {
            (neighbour == .absent ? [] : [plainRow(from: motePair.owner, into: target)])
                + (apart ? [
                    plainRow(from: leafPair.owner, into: apartTarget),
                    ownRow(from: betaPlace, to: apartTarget, reference: .member, sameTarget: true)
                ] : [])
        }

        /// The types' draws from `drawn`: the records on `Fable`'s line are
        /// under an `#if` when its own draw is, whether or not it is on the
        /// syntax side, and `Element` has no USR under its path when its
        /// record is named another way.
        func types(_ drawn: [TypeDraw]) -> [TypeDraw] {
            drawn.enumerated().map { place, draw in
                let respelled = neighbour == .respelledAfter && place == elementPlace
                guard respelled || place == motePlace else {
                    return draw
                }
                return TypeDraw(
                    onSyntax: draw.onSyntax,
                    usrs: respelled ? 0 : draw.usrs,
                    underIf: drawn[fablePlace].underIf
                )
            }
        }
    }

    /// The local type in `Fable`'s static stored property's initial value,
    /// the last type drawn into edges.
    static let crowdedTypes = [CrossCheckSamples.local("Core", "Mote", in: moteContext)]
    /// `Mote`'s key context, which no record has.
    static let moteContext = "Core::Fable::static let value: Int = <initializer>"
    /// `Fable`'s place in the pool.
    static let fablePlace = 22
    /// `Mote`'s place in the pool.
    static let motePlace = 24
    /// `Mote` and the type holding it.
    static let motePair = (local: motePlace, owner: fablePlace)
    /// `Leaf` and a `Collector`; both have one key.
    static let leafPair = (local: leafPlace, owner: firstCollector)
    /// The name of `Element`'s record when it is declared in an extension
    /// that spells its group `Swift.Array`.
    static let respelledElement = "Swift.Array.Element"
    /// The name of another type whose last name is `Fable`.
    static let fableNamesake = "Shelf.Fable"

    /// How many times no neighbour is listed among the neighbours: half the
    /// draws have none.
    static let noNeighbourWeight = 4
    /// What stands beside `Fable`, weighted towards nothing.
    static let neighbours = Array(repeating: Neighbour.absent, count: noNeighbourWeight)
        + [.extensionBefore, .localBefore, .namesakeBefore, .respelledAfter]
    /// How often the `Collector`s have a record each.
    static let apartRate: Float = 0.15

    /// What stands on the two lines.
    static let crowding = zip(
        Pick.element(of: neighbours),
        Gen<Int>.value(in: drawnTypes.indices),
        Gen.bool(apartRate),
        Gen<Int>.value(in: drawnTypes.indices)
    )
    .map { neighbour, target, apart, apartTarget in
        Crowding(neighbour: neighbour, target: target, apart: apart, apartTarget: apartTarget)
    }

    /// A row from the pool's type `source` naming `target` at a plain site,
    /// in both types' targets.
    static func plainRow(from source: Int, into target: Int) -> RowDraw {
        ownRow(from: source, to: target, reference: .plain, sameTarget: true)
    }
}
