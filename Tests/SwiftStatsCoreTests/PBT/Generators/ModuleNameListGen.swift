//
//  ModuleNameListGen.swift
//  SwiftStatsCoreTests
//
//  Lists of targets with their C99 names, for the property of
//  `ModuleNames` (M7b PBT round 2). The names are ten fixed ones,
//  taken in a drawn order. Six of them come in pairs that code points order
//  one way and form C the other (`Zf` and `Ze` with a combining accent), so
//  that a clash's keeper and the warnings' order show which of the two was
//  asked. SwiftPM rejects two targets with one C99 name, so a list with a
//  clash is one no package gives; the code answers for it all the same.
//
//  Forced bound: two names of a list are never equal as `String`s, since
//  `swift package describe` refuses such a package. Assumed bound: nor are
//  two C99 names spelled apart; nobody has checked whether a package with
//  such names builds.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Draws lists of targets and their C99 names.
enum ModuleNameListGen {
    /// A list of targets.
    struct Drawn: Sendable, CustomTestStringConvertible {
        /// Each target's name and its C99 name.
        let targets: [ModuleNameModel.Target]

        /// The targets as a package's description gives them.
        var described: [DescribedTarget] {
            targets.map { target in
                DescribedTarget(
                    name: target.name,
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "",
                    sources: [],
                    c99name: target.c99name
                )
            }
        }

        /// Each target with its C99 name, in ASCII.
        var testDescription: String {
            PBTTrace.ascii(targets.map { "\($0.name) (\($0.c99name))" }.joined(separator: ", "))
        }
    }

    /// The names: two pairs told apart by a dash, and six whose code points
    /// and form C order them apart.
    static let names = [
        "a", "b", "a-b", "a_b", "Zf", "Ze\u{301}", "Zf2", "Ze\u{301}2", "Zf3", "Ze\u{301}3"
    ]
    /// The C99 names that targets share: one that no target has as its
    /// name, and two that one has.
    static let sharedModules = ["one", "a_b", "Zf"]
    /// How many targets a list has.
    static let targetCount = 1...8
    /// How often each target of a list has a C99 name of its own: the
    /// lists that a package can give.
    static let apartRate: Float = 0.3
    /// How many targets on one C99 name are a crowd.
    private static let crowdSize = 3

    /// A clash.
    static let clash = "a C99 name that targets share"
    /// Three targets or more on one C99 name: a message naming the one
    /// before it isn't one naming the keeper.
    static let crowd = "a C99 name that three targets share"
    /// Two C99 names that clash.
    static let twoClashes = "two C99 names that targets share"
    /// A clash whose keeper isn't the first given.
    static let laterKeeper = "a keeper that isn't given first"
    /// A clash where form C would keep another target.
    static let formKeeper = "a clash where form C keeps another"
    /// Warnings that code points alone would order otherwise.
    static let formOrder = "warnings that code points order otherwise"
    /// A C99 name that is another target's name.
    static let crossed = "a C99 name that is another target's name"
    /// Two targets or more and no clash.
    static let noClash = "two targets and no clash"

    /// Every class, for the property and the census.
    static let labels = [clash, crowd, twoClashes, laterKeeper, formKeeper, formOrder, crossed, noClash]

    /// The input: how many targets, whether their C99 names are their own,
    /// a key for each name that orders them, and a shared C99 name for each.
    static let drawn = zip(
        Gen<Int>.value(in: targetCount),
        Gen.bool(apartRate),
        Gen<Int>.value(in: 0...Int.max).array(of: names.count...names.count),
        Pick.element(of: sharedModules).array(of: names.count...names.count)
    )
    .map { count, isApart, keys, picks in
        // A shrink may shorten the keys and the picks (design D7).
        let key = { (index: Int) in index < keys.count ? keys[index] : 0 }
        let order = names.indices.sorted { (key($0), $0) < (key($1), $1) }.prefix(count)
        return Drawn(targets: order.map { index in
            let shared = index < picks.count ? picks[index] : sharedModules[0]
            return (names[index], isApart ? "own\(index)" : shared)
        })
    }

    /// Whether `left` comes before `right` in form C.
    static func isBeforeInFormC(_ left: String, _ right: String) -> Bool {
        ModuleNameModel.isBefore(
            left.precomposedStringWithCanonicalMapping,
            right.precomposedStringWithCanonicalMapping
        )
    }

    /// The classes `drawn` is in, read from its names; the warnings are the
    /// reference's.
    static func labels(of drawn: Drawn) -> [String] {
        let targets = drawn.targets
        let clashes = sharedModules
            .map { module in targets.filter { $0.c99name == module }.map(\.name) }
            .filter { $0.count > 1 }
        let keepers = clashes.map { ($0, $0.min(by: ModuleNameModel.isBefore)) }
        let messages = ModuleNameModel(targets).messages
        let isCrossed = targets.contains { one in
            targets.contains { $0.name != one.name && $0.name == one.c99name }
        }
        let classes = [
            (clashes.isEmpty == false, clash),
            (clashes.contains { $0.count >= crowdSize }, crowd),
            (clashes.count > 1, twoClashes),
            (keepers.contains { sharing, keeper in sharing.first != keeper }, laterKeeper),
            (keepers.contains { sharing, keeper in sharing.min(by: isBeforeInFormC) != keeper }, formKeeper),
            (messages != messages.sorted(by: ModuleNameModel.isBefore), formOrder),
            (isCrossed, crossed),
            (clashes.isEmpty && targets.count > 1, noClash)
        ]
        return classes.filter(\.0).map(\.1)
    }
}
