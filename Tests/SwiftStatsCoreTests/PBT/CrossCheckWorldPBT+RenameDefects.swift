//
//  CrossCheckWorldPBT+RenameDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to `checkRename`, the check of
//  the property that renames a planted world (M7b PBT round 2, design D15):
//  every field of an edge item changed by itself, then the blocks of a
//  plausible wrong cross-check on the world and on its rename.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldPBT {
    /// A way in which one item of a renamed block differs from the item it
    /// was, beyond its names.
    enum FieldChange: String, CaseIterable, Sendable {
        /// The bits of the edge's references.
        case bits = "an edge without its bits"
        /// The column it starts at.
        case column = "an edge at another column"
        /// The file it is in.
        case file = "an edge in another file"
        /// The function a type is local to.
        case home = "an endpoint local to a function"
        /// The line it is on.
        case line = "an edge on another line"
        /// How many rows it stands for.
        case rows = "an edge of one row more"
        /// How many types share an endpoint's key.
        case sharing = "an endpoint shared by two"
        /// The file of a file-scoped endpoint.
        case typeFile = "an endpoint scoped to a file"
    }

    /// How many types share a key two have.
    private static let twoTypes = 2

    /// Expects the check to pass on the blocks of `crossModuleWorld` and its
    /// rename, and to detect `planted`, the output of `defect` on both.
    private static func expectRenameDetected(
        _ defect: String,
        sourceLocation: SourceLocation = #_sourceLocation,
        planted: (CrossCheckFacts, CrossCheckReport) -> CrossCheckReport
    ) {
        let facts = crossModuleWorld.facts
        let renamedFacts = sampleMap.facts(facts)
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(renamedFacts)

        let isRight = checkRename(block, renamed, by: sampleMap)
        #expect(isRight, sourceLocation: sourceLocation)
        #expect(planted(facts, block) == block, sourceLocation: sourceLocation)
        PlantedDefect.expectDetected(defect, sourceLocation: sourceLocation) {
            checkRename(planted(facts, block), planted(renamedFacts, renamed), by: sampleMap)
        }
    }

    /// `edge` with the field `change` says changed.
    private static func changed(_ edge: CrossCheckIndexEdge, _ change: FieldChange) -> CrossCheckIndexEdge {
        let own = edge.source
        let source = CrossCheckEndpoint(
            module: own.module,
            typePath: own.typePath,
            typeFile: change == .typeFile ? "Other.swift" : own.typeFile,
            kindClass: own.kindClass,
            localTo: change == .home ? "Core::func other()" : own.localTo,
            sharedBy: change == .sharing ? twoTypes : own.sharedBy
        )
        return CrossCheckIndexEdge(
            source: source,
            target: edge.target,
            rows: edge.rows + (change == .rows ? 1 : 0),
            mask: change == .bits ? [] : edge.mask,
            file: change == .file ? "Other.swift" : edge.file,
            line: edge.line.map { $0 + (change == .line ? 1 : 0) },
            column: edge.column.map { $0 + (change == .column ? 1 : 0) }
        )
    }

    @Test("a renamed block whose item differs in one field fails the rename check", arguments: FieldChange.allCases)
    func changedFieldDetected(_ change: FieldChange) {
        let facts = Self.crossModuleWorld.facts
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(Self.sampleMap.facts(facts))
        let planted = CrossCheckPBT.replacing(renamed, items: renamed.items.map { item in
            guard case .indexEdge(let edge) = item.detail else {
                return item
            }
            return CrossCheckItem(kind: item.kind, detail: .indexEdge(Self.changed(edge, change)))
        })

        #expect(planted != renamed)
        PlantedDefect.expectDetected(change.rawValue, sourceLocation: #_sourceLocation) {
            Self.checkRename(block, planted, by: Self.sampleMap)
        }
    }

    /// The two edges are M7's, of one family and side, so the block's counts
    /// stay as they were.
    @Test("a renamed block in which two edges have each other's kinds fails the rename check")
    func exchangedKindsDetected() {
        let plants = [
            (CrossCheckCauses.inferredMember, CrossCheckSite(from: "Core/Desk", into: "Core/Lamp", end: .into)),
            (CrossCheckCauses.enumCase, CrossCheckSite(from: "Core/Outer", into: "Core/Day", end: .into))
        ]
        let facts = plants.reduce(CrossCheckWorld.sample) { $1.0.planted(in: $0, at: $1.1) }.facts
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(Self.sampleMap.facts(facts))
        let planted = CrossCheckPBT.replacing(renamed, items: renamed.items.map { item in
            let other: CrossCheckKind = item.kind == .inferredReceiver ? .implicitMemberCase : .inferredReceiver
            return CrossCheckItem(kind: other, detail: item.detail)
        })

        let isRight = Self.checkRename(block, renamed, by: Self.sampleMap)
        #expect(isRight)
        #expect(planted.countsBySide == renamed.countsBySide)
        PlantedDefect.expectDetected("two edges' kinds exchanged", sourceLocation: #_sourceLocation) {
            Self.checkRename(block, planted, by: Self.sampleMap)
        }
    }

    /// The world has a cycle of each side, both `unclassified`, so the block's
    /// counts stay as they were.
    @Test("a renamed block in which two cycles have each other's sides fails the rename check")
    func exchangedSidesDetected() {
        let site = CrossCheckSite(from: "Core/Gamma", into: "Core/Alpha", end: .into)
        let facts = CrossCheckCauses.strayStoredCycle.planted(in: .sample, at: site).facts
        let block = CrossCheck.make(facts)
        let renamed = CrossCheck.make(Self.sampleMap.facts(facts))
        let planted = CrossCheckPBT.replacing(renamed, items: renamed.items.map { item in
            guard case let .cycle(cycle, side) = item.detail else {
                return item
            }
            return CrossCheckItem(kind: item.kind, detail: .cycle(cycle, side: side == .index ? .syntax : .index))
        })

        let isRight = Self.checkRename(block, renamed, by: Self.sampleMap)
        #expect(isRight)
        #expect(planted.countsBySide == renamed.countsBySide)
        PlantedDefect.expectDetected("two cycles' sides exchanged", sourceLocation: #_sourceLocation) {
            Self.checkRename(block, planted, by: Self.sampleMap)
        }
    }

    @Test("a planted defect's blocks fail the rename check: neither world compared")
    func nothingComparedDetected() {
        PlantedDefect.expectDetected("nothing compared", sourceLocation: #_sourceLocation) {
            Self.checkRename(.notCompared(.indexAbsent), .notCompared(.indexAbsent), by: Self.sampleMap)
        }
    }

    /// Rule 7 of an edge asking whether one end's module is `Core`. An edge of
    /// two others takes the next kind that applies, and a cycle through it
    /// may lose its own.
    @Test("a planted defect's blocks fail the rename check: a classifier that knows a module by its name")
    func classifierByNameDetected() {
        Self.expectRenameDetected("rule 7 knows Core by its name") { _, block in
            CrossCheckPBT.replacing(block, items: block.items.map { item in
                let isKnown = CrossCheckSlot(of: item).key.contains { CrossCheckWorld.module(of: $0) == "Core" }
                switch item.detail {
                case .indexEdge(let edge) where item.kind == .crossModule && isKnown == false:
                    let isForeign = edge.mask.contains("foreignTarget")
                    return CrossCheckItem(kind: isForeign ? .extensionPlacement : .unclassified, detail: item.detail)

                case .cycle where item.kind == .crossModuleCycle && isKnown == false:
                    return CrossCheckItem(kind: .unclassified, detail: item.detail)

                default:
                    return item
                }
            })
        }
    }

    @Test("a planted defect's blocks fail the rename check: self pairs counted for the old names alone")
    func excludedByNameDetected() {
        Self.expectRenameDetected("self pairs known by the old names") { facts, block in
            let known = facts.syntaxPairs.count { $0.fromModule == $0.toModule && $0.fromModule == "Core" }
            let implicit = block.excluded?.implicitModulePairs ?? 0
            return CrossCheckReport(
                notCompared: nil,
                agreements: block.agreements,
                excluded: CrossCheckReport.Excluded(selfPairs: known, implicitModulePairs: implicit),
                items: block.items
            )
        }
    }

    @Test("a planted defect's blocks fail the rename check: a name written with its accent composed")
    func respelledNameDetected() {
        Self.expectRenameDetected("names written in NFC") { facts, _ in
            CrossCheck.make(CrossCheckRenameMap(names: ["E\u{301}cho": "\u{C9}cho"]).facts(facts))
        }
    }
}
