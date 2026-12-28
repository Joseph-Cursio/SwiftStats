//
//  FunctionCouplingMapperPBT+Placement.swift
//  SwiftStatsCoreTests
//
//  The placement of a subscript's parameters (M7b, design §2.2) over
//  joined records of shapes no scan gives (`PlacementEditGen`): several
//  accessors that carry parameters, listed in any order, and owners that
//  aren't subscripts. Each subscript that joined no record takes the
//  parameter kinds of its first carrying accessor, by line and then
//  column, and no other record is given any.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// The base runs of `placementTakesTheFirstCarrier`, over the engine's
    /// 100: a draw costs microseconds. Its rarest required classes, a first
    /// carrier listed after another and two carriers on one line, come in
    /// 106 each of `PlacementEditGenTests`' 1,000 draws. Design D14's 10⁻⁶
    /// asks for 124 runs, and with the margin of a half
    /// ln(10⁻⁶)/ln(1 − 0.106/1.5) = 188.5, so 189; 300 miss one with chance
    /// `(1 - 0.106)^300`, about 2.5 × 10⁻¹⁵.
    static let placementRuns = 300
    /// The classes `placementTakesTheFirstCarrier` must reach.
    static let placementAntecedents = [
        PlacementEditGen.severalCarriers, PlacementEditGen.listedOutOfOrder, PlacementEditGen.carriersOnOneLine,
        PlacementEditGen.firstCarriesNone, PlacementEditGen.otherOwner, PlacementEditGen.nestedCarrier,
        PlacementEditGen.joinedSubscript, PlacementEditGen.withoutCoupling, PlacementEditGen.noCarrier
    ]

    /// Whether `placed`, by the records' places, is what the model places
    /// on `owners`: the first carrier's parameter kinds on each subscript
    /// that joined nothing, and nothing else. Records an issue for each
    /// place that differs.
    static func checkPlacement(_ placed: [Int: FunctionCoupling], _ owners: [PlacementModel.Owner]) -> Bool {
        let wanted = PlacementModel.placements(of: owners)
        let places = Set(placed.keys).union(wanted.keys).sorted()
        return FunctionIdentityPBT.holds(
            places.map { place in
                (
                    placed[place] == wanted[place],
                    "gives record \(place) \(spelled(placed[place])), not \(spelled(wanted[place]))"
                )
            },
            subject: "the placement"
        )
    }

    /// Invariant: each subscript that joined no record is given the
    /// parameter kinds of the first of its accessors, by start line and
    /// then column, that joined a record with parameters in a module with
    /// coupling, as `throughAccessors` with no fan-out and no shared state;
    /// one without such an accessor, and every other record, is given
    /// nothing.
    /// Why it holds: design §2.2 (the placement starts from SwiftStats'
    /// subscripts and takes the first accessor in source order whose
    /// SwiftCodeMetrics parameters aren't nil).
    /// Why it might not: a scan gives a subscript one such accessor and a
    /// `func` none, so only synthetic records tell the order and the
    /// owner's kind apart.
    /// Oracle: model (`PlacementModel`, a minimum over the carriers written
    /// from the design; it shares only the result's type with the
    /// product); planted defects: the last carrier taken, the column
    /// compared before the line (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "each unjoined subscript takes the parameters of its first carrying accessor, and nothing else is placed",
        .timeLimit(PBTBudget.timeLimit)
    )
    func placementTakesTheFirstCarrier() async {
        let base = PlacementEdit.Base()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.placementRuns), input: PlacementEditGen.drawn) { edit in
            PBTTrace.note(edit)
            PlacementEditGen.labels(of: edit).forEach(tally.fire)
            let placed = FunctionCouplingMapper.placements(in: edit.joined, syntax: base.syntax)
            if Self.checkPlacement(placed, edit.modelOwners) == false {
                PBTTrace.firstFailure(edit, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.placementAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
