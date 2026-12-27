//
//  CrossCheckWorldPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the check that the
//  planted worlds' properties make (M7b PBT round 2, design D15). First every
//  way a block can differ from its world that `checkItems` says it sees, one
//  at a time. Then, for each family group, the output of a plausible wrong
//  cross-check on one entry's world: a function of the block, checked against
//  that cross-check in scratch. The check must pass on the block and
//  fail on the defect's.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// A way in which a block differs from its world.
    enum BlockChange: String, CaseIterable, Sendable {
        /// A family agrees on one more.
        case agreementMore = "an agreement counted twice"
        /// A family has no agreements.
        case agreementsLost = "a family's agreements left out"
        /// The block isn't compared.
        case notCompared = "the sides not compared"
        /// The block isn't compared, and says all it did when it was.
        case notComparedStillListed = "the sides not compared, though listed"
        /// An item is listed twice.
        case itemDoubled = "an item listed twice"
        /// An item isn't listed.
        case itemLost = "an item left out"
        /// An item that the world doesn't have.
        case itemMore = "an item of a pair both sides hold"
        /// An item has another key.
        case keyChanged = "a cycle without its last member"
        /// An item has another kind.
        case kindChanged = "an item of another kind"
        /// One more pair left out.
        case pairExcluded = "a pair wrongly left out"
        /// An item is on the other side.
        case sideChanged = "a cycle on the other side"
    }

    /// The sample with `attributeCycle`: M7's edge closes a path that both
    /// sides have, so it gives a cycle, an edge and a referrer.
    private static let closedPath = CrossCheckCauses.attributeCycle.planted(
        in: .sample,
        at: CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
    )

    /// `block` with its cycles' members and side replaced by what `change`
    /// makes of them.
    private static func changingCycles(
        _ block: CrossCheckReport,
        _ change: ([CrossCheckEndpoint], CrossCheckSide) -> ([CrossCheckEndpoint], CrossCheckSide)
    ) -> CrossCheckReport {
        CrossCheckPBT.replacing(block, items: block.items.map { item in
            guard case let .cycle(cycle, side) = item.detail else {
                return item
            }
            let (members, newSide) = change(cycle.members, side)
            let detail = CrossCheckItem.Cycle(members: members, overlapping: cycle.overlapping)
            return CrossCheckItem(kind: item.kind, detail: .cycle(detail, side: newSide))
        })
    }

    /// `block` with `agreements` and `excluded` in place of its own.
    private static func replacing(
        _ block: CrossCheckReport,
        agreements: [CrossCheckReport.Agreement],
        excluded: CrossCheckReport.Excluded?
    ) -> CrossCheckReport {
        CrossCheckReport(notCompared: nil, agreements: agreements, excluded: excluded, items: block.items)
    }

    /// `block` changed in the way `change` says.
    private static func changed(_ block: CrossCheckReport, _ change: BlockChange) -> CrossCheckReport {
        switch change {
        case .agreementMore:
            let more = block.agreements.prefix(1).map { own in
                CrossCheckReport.Agreement(family: own.family, count: own.count + 1)
            }
            return replacing(block, agreements: more + block.agreements.dropFirst(), excluded: block.excluded)

        case .agreementsLost:
            return replacing(block, agreements: block.agreements.dropLast(), excluded: block.excluded)

        case .itemDoubled:
            return CrossCheckPBT.replacing(block, items: block.items.prefix(1) + block.items)

        case .itemLost:
            return CrossCheckPBT.replacing(block, items: block.items.dropLast())

        case .itemMore:
            let pair = CrossCheckItem.IndexPair(
                fromModule: "App", toModule: "Core", edgeKind: "package", references: 1, files: 1
            )
            let more = CrossCheckItem(kind: .unclassified, detail: .indexPair(pair))
            return CrossCheckPBT.replacing(block, items: [more] + block.items)

        case .keyChanged:
            return changingCycles(block) { members, side in (members.dropLast(), side) }

        case .kindChanged:
            return CrossCheckPBT.relabelling(block, .attributeName, as: .signatureExpression)

        case .notCompared, .notComparedStillListed:
            let listed = change == .notCompared ? .notCompared(.indexAbsent) : block
            return CrossCheckReport(
                notCompared: .indexAbsent,
                agreements: listed.agreements,
                excluded: listed.excluded,
                items: listed.items
            )

        case .pairExcluded:
            let excluded = block.excluded.map { own in
                CrossCheckReport.Excluded(
                    selfPairs: own.selfPairs,
                    implicitModulePairs: own.implicitModulePairs + 1
                )
            }
            return replacing(block, agreements: block.agreements, excluded: excluded)

        case .sideChanged:
            return changingCycles(block) { members, _ in (members, .syntax) }
        }
    }

    /// Expects the check to pass on `world`'s block and to detect `planted`,
    /// the output of `defect`.
    static func expectDetected(
        _ defect: String,
        in world: CrossCheckWorld,
        sourceLocation: SourceLocation,
        planted: (CrossCheckReport) -> CrossCheckReport
    ) {
        let block = CrossCheck.make(world.facts)
        let changed = planted(block)

        let isRight = checkItems(world, block)
        #expect(isRight, sourceLocation: sourceLocation)
        #expect(changed != block, sourceLocation: sourceLocation)
        PlantedDefect.expectDetected(defect, sourceLocation: sourceLocation) {
            checkItems(world, changed)
        }
    }

    @Test("a block that differs from its world in one way fails the check", arguments: BlockChange.allCases)
    func changedBlockDetected(_ change: BlockChange) {
        Self.expectDetected(change.rawValue, in: Self.closedPath, sourceLocation: #_sourceLocation) { block in
            Self.changed(block, change)
        }
    }

    @Test("a planted defect's block fails the planted worlds' check: an import the toolchain implies, by its #if")
    func toolchainImportByConditionDetected() {
        let site = CrossCheckSite(from: "Core", into: "SwiftShims", end: .into)
        let world = CrossCheckCauses.toolchainImport.planted(in: .sample, at: site)

        Self.expectDetected("rule 1 before rule 8", in: world, sourceLocation: #_sourceLocation) { block in
            CrossCheckPBT.relabelling(block, .systemModule, as: .buildConfiguration)
        }
    }
}
