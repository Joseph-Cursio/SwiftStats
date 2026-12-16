//
//  TypeEdgeMaskPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  The type edge properties' named examples (M7b, design §9.4), each
//  calling its property's check: the M7 Index and the Coupling fixtures'
//  recordings unedited, and the Coupling recording with a symbol's
//  references dropped and an occurrence's implicit role toggled; and
//  meta-tests feeding planted defects' rows to the checks: a row
//  dropped, `otherTarget` on every row, two rows swapped, the `nested` bit dropped, a type
//  mention classed before the implicit role, placement bits on container
//  rows; and the order key `countsFollowRows` builds, against §5.4's list.
//

@testable import SwiftStatsCore
import Testing

extension TypeEdgeMaskPBT {
    /// The fixed edit's picks: a symbol's references, a toggled role, a
    /// dropped occurrence.
    static let (symbolPick, togglePick, dropPick) = (7, 40, 41)
    /// A fixed edit of the Coupling recording.
    static let fixedVariant = IndexVariant(fixture: 1, edits: [
        IndexVariant.Edit(pick: symbolPick, action: .dropSymbol),
        IndexVariant.Edit(pick: togglePick, action: .toggleImplicit),
        IndexVariant.Edit(pick: dropPick, action: .drop)
    ])

    /// `rows` with each mask changed by `change`.
    static func remasked(_ rows: [TypeEdges.Row], _ change: (TypeEdges.Row) -> TypeEdgeMask) -> [TypeEdges.Row] {
        rows.map { row in
            TypeEdges.Row(
                toUsr: row.toUsr,
                toType: row.toType,
                from: row.from,
                mask: change(row),
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
    }

    /// `rows` keyed as the model keys them.
    static func keyed(_ rows: [TypeEdges.Row]) -> [TypeEdgeMaskModel.Pair: TypeEdgeMask] {
        Dictionary(rows.map { row in
            let referrer = switch row.from {
            case let .owner(usr, _):
                "0|\(usr)"

            case .container(let description):
                "1|\(description)"
            }
            return (TypeEdgeMaskModel.Pair(referenced: row.toUsr, referrer: referrer), row.mask)
        }) { first, _ in first }
    }

    @Test("the M7 Index and the Coupling fixtures' recordings, unedited, keep both laws", arguments: [0, 1])
    func uneditedExample(fixture: Int) throws {
        let harness = try TypeEdgeVariantHarness(IndexVariant.fixtures[fixture])
        defer { harness.remove() }
        let run = try harness.run(harness.source)
        let rows = run.coupling.typeEdges.rows

        #expect(Self.checkCounts(types: run.coupling.types, rows: rows, ownership: run.input.ownership))
        #expect(Self.checkMasks(rows: Self.keyed(rows), model: TypeEdgeMaskModel.masks(run.input)))
        #expect(rows.contains { $0.mask.contains(fixture == 0 ? .nested : .foreignTarget) })
        #expect(rows.contains { $0.mask.contains(.edge) })
        #expect(rows.contains { $0.mask.contains(.siteAttributeName) } == (fixture == 1))
    }

    @Test("the Coupling recording with a symbol's references dropped and a role toggled keeps both laws")
    func editedExample() throws {
        let harness = try TypeEdgeVariantHarness(.coupling)
        defer { harness.remove() }
        let base = try harness.run(harness.source)
        let run = try harness.run(Self.fixedVariant.applied(to: harness.source))
        let rows = run.coupling.typeEdges.rows

        #expect(Self.checkCounts(types: run.coupling.types, rows: rows, ownership: run.input.ownership))
        #expect(Self.checkMasks(rows: Self.keyed(rows), model: TypeEdgeMaskModel.masks(run.input)))
        #expect(Self.keyed(rows) != Self.keyed(base.coupling.typeEdges.rows))
    }

    @Test("countsFollowRows builds an owner's and a container's order key from their fields, as §5.4 lists them")
    func orderKeyExample() {
        let target = TypeIdentity(module: "M", typePath: "T", typeFile: "")
        let ownerType = TypeIdentity(module: "N", typePath: "O", typeFile: "o.swift")
        let row = { (from: TypeEdges.Referrer) in
            TypeEdges.Row(toUsr: "s:T", toType: target, from: from, mask: [], file: "f.swift", line: 1, column: 1)
        }
        let owner = row(.owner(usr: "s:O", identity: ownerType))
        let container = row(.container("file:f.swift"))

        #expect(Self.orderKey(owner) == ["M", "T", "", "s:T", "0", "N", "O", "o.swift", "s:O", ""])
        #expect(Self.orderKey(container) == ["M", "T", "", "s:T", "1", "", "", "", "", "file:f.swift"])
    }

    @Test("a planted defect's rows fail countsFollowRows' and maskMatchesModel's laws")
    func defectsDetected() throws {
        let harness = try TypeEdgeVariantHarness(.index)
        defer { harness.remove() }
        let run = try harness.run(harness.source)
        let rows = run.coupling.typeEdges.rows
        let model = TypeEdgeMaskModel.masks(run.input)
        let counts = { (changed: [TypeEdges.Row]) in
            Self.checkCounts(types: run.coupling.types, rows: changed, ownership: run.input.ownership)
        }
        let masks = { (changed: [TypeEdges.Row]) in Self.checkMasks(rows: Self.keyed(changed), model: model) }
        let isContainer = { (row: TypeEdges.Row) -> Bool in
            if case .container = row.from {
                return true
            }
            return false
        }

        PlantedDefect.expectDetected("a row dropped", sourceLocation: #_sourceLocation) {
            counts(Array(rows.dropFirst()))
        }
        PlantedDefect.expectDetected("otherTarget on every row", sourceLocation: #_sourceLocation) {
            counts(Self.remasked(rows) { $0.mask.union(.otherTarget) })
        }
        PlantedDefect.expectDetected("two rows swapped", sourceLocation: #_sourceLocation) {
            counts([rows[1], rows[0]] + rows.dropFirst(2))
        }
        PlantedDefect.expectDetected("the nested bit dropped", sourceLocation: #_sourceLocation) {
            masks(Self.remasked(rows) { $0.mask.subtracting(.nested) })
        }
        PlantedDefect.expectDetected("a mention classed before the implicit role", sourceLocation: #_sourceLocation) {
            masks(Self.remasked(rows) { row in
                row.mask.contains(.implicit) ? row.mask.union([.typeMention, .sitePlain]) : row.mask
            })
        }
        PlantedDefect.expectDetected("placement bits on container rows", sourceLocation: #_sourceLocation) {
            masks(Self.remasked(rows) { row in isContainer(row) ? row.mask.union(.ownerTarget) : row.mask })
        }
    }
}
