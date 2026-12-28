//
//  FunctionCouplingMapperPBT+PlacementExamples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the placement (M7b, design §2.2), each calling the
//  property's check: two carriers listed in reverse order, a `func` that
//  owns a carrying accessor, and a first accessor that joined nothing. And
//  a meta-test that feeds planted defects' placements to that check.
//

@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// An accessor at `line` and `column` that carries the parameters of
    /// the base's function `function`, unless it joined nothing.
    static func accessor(line: Int, column: Int, function: Int, isJoined: Bool) -> PlacementEdit.Child {
        PlacementEdit.Child(isAccessor: true, isJoined: isJoined, function: function, line: line, column: column)
    }

    /// Joined records of one owner of kind `kind` that joined nothing, its
    /// children listed after it, last first.
    static func reversedEdit(_ kind: PlacementModel.OwnerKind, _ children: [PlacementEdit.Child]) -> PlacementEdit {
        PlacementEdit(
            owners: [PlacementEdit.Owner(kind: kind, isJoined: false, isAnalysed: true, children: children)],
            places: [0] + children.indices.map { children.count - $0 }
        )
    }

    /// What the product places on `edit`'s records.
    static func placed(_ edit: PlacementEdit) -> [Int: FunctionCoupling] {
        FunctionCouplingMapper.placements(in: edit.joined, syntax: PlacementEdit.Base().syntax)
    }

    /// What a placement that takes the least carrier by `precedes` puts on
    /// `owners`' subscripts.
    static func planted(
        _ owners: [PlacementModel.Owner],
        by precedes: (PlacementModel.Child, PlacementModel.Child) -> Bool
    ) -> [Int: FunctionCoupling] {
        owners.reduce(into: [:]) { placed, owner in
            let carriers = owner.children.filter { $0.carried != nil }
            placed[owner.place] = carriers.min(by: precedes).map { carrier in
                FunctionCoupling(status: .placed, fanOut: nil, parameters: carrier.carried, common: nil)
            }
        }
    }

    @Test("of two carriers listed last first, the first in the source gives its parameters")
    func reversedCarriers() {
        let edit = Self.reversedEdit(.subscript, [
            Self.accessor(line: 2, column: 5, function: 1, isJoined: true),
            Self.accessor(line: 2, column: 15, function: 2, isJoined: true)
        ])
        let placed = Self.placed(edit)

        #expect(Self.checkPlacement(placed, edit.modelOwners))
        #expect(placed.mapValues(\.parameters) == [0: PlacementEdit.kinds[1]])
    }

    @Test("a func that owns a carrying accessor is given nothing")
    func functionIsNotPlaced() {
        let edit = Self.reversedEdit(.function, [
            Self.accessor(line: 2, column: 5, function: 1, isJoined: true)
        ])
        let placed = Self.placed(edit)

        #expect(Self.checkPlacement(placed, edit.modelOwners))
        #expect(placed.isEmpty)
    }

    @Test("a first accessor that joined nothing is passed over for the second")
    func unjoinedAccessorIsPassedOver() {
        let edit = Self.reversedEdit(.subscript, [
            Self.accessor(line: 2, column: 5, function: 1, isJoined: false),
            Self.accessor(line: 3, column: 5, function: 4, isJoined: true)
        ])
        let placed = Self.placed(edit)

        #expect(Self.checkPlacement(placed, edit.modelOwners))
        #expect(placed.mapValues(\.parameters) == [0: PlacementEdit.kinds[4]])
    }

    @Test("a planted defect's placement fails placementTakesTheFirstCarrier's law")
    func placementDefectsDetected() {
        let owners = Self.reversedEdit(.subscript, [
            Self.accessor(line: 2, column: 9, function: 1, isJoined: true),
            Self.accessor(line: 3, column: 5, function: 2, isJoined: true)
        ])
        .modelOwners

        #expect(Self.checkPlacement(Self.planted(owners) { ($0.line, $0.column) < ($1.line, $1.column) }, owners))
        PlantedDefect.expectDetected("the last carrier taken", sourceLocation: #_sourceLocation) {
            Self.checkPlacement(Self.planted(owners) { ($0.line, $0.column) > ($1.line, $1.column) }, owners)
        }
        PlantedDefect.expectDetected("the column compared before the line", sourceLocation: #_sourceLocation) {
            Self.checkPlacement(Self.planted(owners) { ($0.column, $0.line) < ($1.column, $1.line) }, owners)
        }
    }
}
