//
//  PlacementEditGen.swift
//  SwiftStatsCoreTests
//
//  Draws joined records around subscripts, functions and initialisers
//  (`PlacementEdit`): most owners are subscripts that joined nothing, most
//  children accessors that joined a function with parameters, two children
//  often on one line, and the records mostly listed out of source order.
//  A failing draw shrinks toward one subscript with no child, its records
//  in source order.
//

import PropertyBased
@testable import SwiftStatsCore

/// Generators of joined records around owners.
enum PlacementEditGen {
    /// A child's decisions, before its position is known.
    struct Step: Sendable {
        /// Whether it is an accessor.
        let isAccessor: Bool
        /// Whether it joined a record.
        let isJoined: Bool
        /// Which of the base's functions, nil for the getter.
        let function: Int?
        /// Whether it stands on the line of the child before it.
        let isOnSameLine: Bool
        /// Its column on a line of its own.
        let column: Int
    }

    /// The kinds of an owner that isn't a subscript.
    static let otherKinds: [PlacementModel.OwnerKind] = [.function, .initializer]
    /// How many owners are drawn.
    static let ownerCount = 1...3
    /// How many children an owner has.
    static let childCount = 0...4
    /// How often an owner isn't a subscript.
    static let otherOwnerRate: Float = 0.2
    /// How often an owner joined a record of its own.
    static let ownRecordRate: Float = 0.15
    /// How often its children's records have no coupling.
    static let bareRate: Float = 0.15
    /// How often a child is a nested `func`.
    static let nestedRate: Float = 0.15
    /// How often a child joined nothing.
    static let unjoinedRate: Float = 0.1
    /// How often a child's record is a function's, whose parameters it
    /// carries.
    static let carryingRate: Float = 0.65
    /// How often a child stands on the line of the one before it.
    static let sameLineRate: Float = 0.4
    /// The columns of a child on a line of its own.
    static let columns = 1...20
    /// How far to the right the next child on one line stands.
    static let columnStep = 10
    /// How often the records are listed out of order.
    static let shuffledRate: Float = 0.7
    /// The most records a draw has.
    static let mostRecords = ownerCount.upperBound * (childCount.upperBound + 1)

    /// What a draw counts for a subscript with two carriers or more.
    static let severalCarriers = "a subscript with several carriers"
    /// What it counts when its first carrier is listed after another.
    static let listedOutOfOrder = "a first carrier listed after another"
    /// What it counts when its first two carriers are on one line.
    static let carriersOnOneLine = "two first carriers on one line"
    /// What it counts when its first child carries nothing and another
    /// does.
    static let firstCarriesNone = "a first child that carries nothing"
    /// What it counts for a `func` or `init` whose accessor carries.
    static let otherOwner = "an owner that is no subscript, with a carrier"
    /// What it counts for a nested `func` joined to a function, which would
    /// give the subscript other parameters if any child could.
    static let nestedCarrier = "a nested function in a first carrier's place"
    /// What it counts for a joined subscript whose accessor carries.
    static let joinedSubscript = "a joined subscript with a carrier"
    /// What it counts for a subscript whose accessors would carry, had
    /// their module coupling.
    static let withoutCoupling = "a carrier in a module without coupling"
    /// What it counts for a subscript none of whose children carries.
    static let noCarrier = "a subscript with no carrier"

    /// One child's decisions.
    static let step = zip(
        Gen.bool(nestedRate),
        Gen.bool(unjoinedRate),
        Gen<Int>.value(in: PlacementEdit.functions.indices).optional(valueRate: carryingRate),
        Gen.bool(sameLineRate),
        Gen<Int>.value(in: columns)
    )
    .map { isNested, isUnjoined, function, isOnSameLine, column in
        Step(
            isAccessor: isNested == false,
            isJoined: isUnjoined == false,
            function: function,
            isOnSameLine: isOnSameLine,
            column: column
        )
    }

    /// One owner and its children.
    static let owner = zip(
        Gen.bool(otherOwnerRate),
        Pick.element(of: otherKinds),
        Gen.bool(ownRecordRate),
        Gen.bool(bareRate),
        step.array(of: childCount)
    )
    .map { isOther, otherKind, isJoined, isBare, steps in
        PlacementEdit.Owner(
            kind: isOther ? otherKind : .subscript,
            isJoined: isJoined,
            isAnalysed: isBare == false,
            children: children(steps)
        )
    }

    /// Joined records around one to three owners.
    static let drawn = zip(owner.array(of: ownerCount), Gen.bool(shuffledRate), RawCouplingGen.keys(mostRecords))
        .map { owners, isShuffled, keys in
            let count = owners.map { $0.children.count + 1 }.reduce(0, +)
            let places = isShuffled ? RawCouplingGen.order(Array(keys.prefix(count))) : Array(0..<count)
            return PlacementEdit(owners: owners, places: places)
        }

    /// The children `steps` make, each after the one before it.
    static func children(_ steps: [Step]) -> [PlacementEdit.Child] {
        var line = 1
        var column = 1
        return steps.map { step in
            if step.isOnSameLine {
                column += columnStep
            } else {
                line += 1
                column = step.column
            }
            return PlacementEdit.Child(
                isAccessor: step.isAccessor,
                isJoined: step.isJoined,
                function: step.function,
                line: line,
                column: column
            )
        }
    }

    /// The classes `edit` falls in, by its decisions alone.
    static func labels(of edit: PlacementEdit) -> [String] {
        var reached: Set<String> = []
        var number = 0
        for next in edit.owners {
            let listed = edit.places[(number + 1)...].prefix(next.children.count)
            number += next.children.count + 1
            let carrying = zip(next.children, listed).filter { child, _ in
                child.isAccessor && child.isJoined && child.function != nil
            }
            reached.formUnion(labels(of: next, carriers: carrying.map(\.0), places: carrying.map(\.1)))
        }
        return reached.sorted()
    }

    /// The classes `owner` falls in, whose accessors `carriers`, in source
    /// order and listed at `places`, joined a function.
    private static func labels(
        of owner: PlacementEdit.Owner,
        carriers: [PlacementEdit.Child],
        places: [Int]
    ) -> [String] {
        guard owner.isAnalysed else {
            return owner.kind == .subscript && owner.isJoined == false && carriers.isEmpty == false
                ? [withoutCoupling]
                : []
        }
        guard owner.kind == .subscript else {
            return owner.isJoined || carriers.isEmpty ? [] : [otherOwner]
        }
        guard owner.isJoined == false else {
            return carriers.isEmpty ? [] : [joinedSubscript]
        }
        let first = owner.children.first
        let startsCarrying = first.map { $0.isAccessor && $0.isJoined && $0.function != nil } ?? true
        let joined = owner.children.first { $0.isJoined && $0.function != nil }
        return [
            (noCarrier, carriers.isEmpty),
            (severalCarriers, carriers.count > 1),
            (listedOutOfOrder, places.min() != places.first),
            (carriersOnOneLine, carriers.count > 1 && carriers[0].line == carriers[1].line),
            (firstCarriesNone, carriers.isEmpty == false && startsCarrying == false),
            (nestedCarrier, joined?.function != carriers.first?.function)
        ]
        .filter(\.1)
        .map(\.0)
    }
}
