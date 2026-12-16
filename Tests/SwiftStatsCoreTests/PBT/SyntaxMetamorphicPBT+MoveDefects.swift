//
//  SyntaxMetamorphicPBT+MoveDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.7's shared check
//  (`checkMove`; design D15, design-v2 §9): `typeFile` set for every
//  top-level type; each type's file kept from before the move; a local
//  type's file kept though its host moves, or changed though its host
//  stays; and the import pairs or unresolved extensions stored backwards.
//  Each defect is a change to the measured block giving the planted
//  product's output on `moveOfANestingParent`'s measures
//  (`nestingParentEdit`), or, for the local types, on
//  `moveTakesItsLocalType`'s (`localHostsEdit`), and the check must fail
//  on it. The other planted defects, extension facts joined only within
//  the type's file and the walk's file order dropped, need the product's
//  join and walk and are calibrated in scratch only.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `built` with its block's JSON changed by `adjust` and read back,
    /// or nil when it doesn't read back.
    static func adjusted(
        _ built: SyntaxCouplingBuilder.Built,
        by adjust: (Any) -> Any
    ) -> SyntaxCouplingBuilder.Built? {
        guard let data = try? JSONEncoder().encode(built.report),
              let object = try? JSONSerialization.jsonObject(with: data),
              let changed = try? JSONSerialization.data(withJSONObject: adjust(object)),
              let report = try? JSONDecoder().decode(SyntaxCouplingReport.self, from: changed) else {
            return nil
        }
        return SyntaxCouplingBuilder.Built(report: report, moduleValues: built.moduleValues, warnings: built.warnings)
    }

    /// The block JSON `object` with `change` applied to every identity in
    /// it, at any depth: each object holding a `typePath` and a
    /// `typeFile`.
    static func identitiesChanged(_ object: Any, by change: ([String: Any]) -> [String: Any]) -> Any {
        if var members = object as? [String: Any] {
            if members["typePath"] != nil, members["typeFile"] != nil {
                members = change(members)
            }
            return members.mapValues { identitiesChanged($0, by: change) }
        }
        if let elements = object as? [Any] {
            return elements.map { identitiesChanged($0, by: change) }
        }
        return object
    }

    /// The block JSON `object` as a product setting `typeFile` for every
    /// top-level type would give it: each nominal, non-local identity
    /// whose path has one component takes its type's `file`, wherever it
    /// appears (a type, an edge's endpoint, a cycle's member).
    static func typeFileForEveryTopLevelType(_ object: Any) -> Any {
        let key = { (members: [String: Any]) in
            "\(members["module"] ?? "")\(field)\(members["typePath"] ?? "")"
        }
        let types = (object as? [String: Any])?["types"] as? [[String: Any]] ?? []
        let fileOf = Dictionary(types.map { (key($0), $0["file"] as? String ?? "") }) { first, _ in first }
        return identitiesChanged(object) { members in
            let path = members["typePath"] as? String ?? ""
            guard members["kindClass"] as? String == "nominal", (members["localTo"] as? String)?.isEmpty == true,
                  path.contains(".") == false, let file = fileOf[key(members)] else {
                return members
            }
            var changed = members
            changed["typeFile"] = file
            return changed
        }
    }

    /// The block JSON `object` as a product keeping each type's file from
    /// `original`, the block before the move, would give it: each type
    /// whose path `original` stores takes its file there.
    static func filesKept(_ object: Any, from original: SyntaxCouplingBuilder.Built) -> Any {
        let fileOf = Dictionary(original.report.types.map { ($0.typePath, $0.file) }) { first, _ in first }
        guard var block = object as? [String: Any], let types = block["types"] as? [[String: Any]] else {
            return object
        }
        block["types"] = types.map { type in
            var kept = type
            kept["file"] = fileOf[type["typePath"] as? String ?? ""] ?? type["file"]
            return kept
        }
        return block
    }

    /// The block JSON `object` with the file of each type whose path is
    /// `path` set to `file`.
    static func fileSet(_ object: Any, ofTypesAt path: String, to file: String) -> Any {
        guard var block = object as? [String: Any], let types = block["types"] as? [[String: Any]] else {
            return object
        }
        block["types"] = types.map { type in
            var changed = type
            changed["file"] = type["typePath"] as? String == path ? file : type["file"]
            return changed
        }
        return block
    }

    /// `built` with two entries in each module-level list stored in an
    /// order (the import pairs, unresolved extensions and warnings), in
    /// place of its own, the list `backwards` names by its key in
    /// `moduleLists` last entry first: no draft gives an unresolved
    /// extension or a warning, so a list to reorder is made here.
    static func listingTwo(
        _ built: SyntaxCouplingBuilder.Built,
        backwards: String?
    ) -> SyntaxCouplingBuilder.Built {
        let names = ["Core", "Util"]
        let order = { (list: String) in list == backwards ? names.reversed() : names }
        let report = built.report
        return SyntaxCouplingBuilder.Built(
            report: SyntaxCouplingReport(
                types: report.types,
                typeEdges: report.typeEdges,
                typeCycles: report.typeCycles,
                moduleEdges: order("import pairs").map { name in
                    SyntaxModuleEdge(
                        fromModule: "Alpha",
                        toModule: name,
                        facts: 1,
                        conditionalFacts: 0,
                        exportedFacts: 0,
                        conditions: [],
                        files: 1
                    )
                },
                unresolvedExtensions: order("unresolved extensions").map { name in
                    SyntaxUnresolvedExtension(module: "Alpha", extendedType: name, file: "", line: 0)
                },
                crossCheck: report.crossCheck
            ),
            moduleValues: built.moduleValues,
            warnings: order(warningList).map { ScanWarning(file: nil, message: $0) }
        )
    }

    @Test("a planted defect's block fails movingADeclarationKeepsTheBlock's law: typeFile set for every top-level type")
    func typeFileDefectDetected() {
        let edit = Self.nestingParentEdit()
        guard let (original, moved) = Self.moveMeasures(edit),
              let plantedOriginal = Self.adjusted(original, by: Self.typeFileForEveryTopLevelType),
              let plantedMoved = Self.adjusted(moved, by: Self.typeFileForEveryTopLevelType) else {
            Issue.record("the drafted package couldn't be written or its block read back")
            return
        }

        #expect(Self.checkMove(moved, original: original, edit: edit))
        #expect(plantedMoved.report.types.map(\.typeFile) == ["Sources/Alpha/extra.swift", "", ""])
        PlantedDefect.expectDetected("typeFile set for every top-level type", sourceLocation: #_sourceLocation) {
            Self.checkMove(plantedMoved, original: plantedOriginal, edit: edit)
        }
    }

    @Test("a planted defect's block fails movingADeclarationKeepsTheBlock's law: each type's file kept from before")
    func keptFilesDefectDetected() {
        let edit = Self.nestingParentEdit()
        guard let (original, moved) = Self.moveMeasures(edit),
              let planted = Self.adjusted(moved, by: { Self.filesKept($0, from: original) }) else {
            Issue.record("the drafted package couldn't be written or its block read back")
            return
        }

        #expect(Self.checkMove(moved, original: original, edit: edit))
        #expect(Self.files(planted) == ["A0", "A0.A1", "A0.A2"].map { "\($0) Sources/Alpha/Main.swift" })
        PlantedDefect.expectDetected("each type's file kept from before the move", sourceLocation: #_sourceLocation) {
            Self.checkMove(planted, original: original, edit: edit)
        }
    }

    @Test("a planted defect's block fails movingADeclarationKeepsTheBlock's law: a local type's file not its host's")
    func localFileDefectsDetected() {
        let edit = Self.localHostsEdit()
        let (main, extra) = ("Sources/Alpha/Main.swift", "Sources/Alpha/extra.swift")
        guard let (original, moved) = Self.moveMeasures(edit),
              let left = Self.adjusted(moved, by: { Self.fileSet($0, ofTypesAt: "Local0", to: main) }),
              let taken = Self.adjusted(moved, by: { Self.fileSet($0, ofTypesAt: "Local1", to: extra) }) else {
            Issue.record("the drafted package couldn't be written or its block read back")
            return
        }

        #expect(Self.checkMove(moved, original: original, edit: edit))
        #expect(Self.files(left) == ["A0 \(extra)", "A1 \(main)", "Local0 \(main)", "Local1 \(main)"])
        #expect(Self.files(taken) == ["A0 \(extra)", "A1 \(main)", "Local0 \(extra)", "Local1 \(extra)"])
        PlantedDefect.expectDetected("a local type left when its host moves", sourceLocation: #_sourceLocation) {
            Self.checkMove(left, original: original, edit: edit)
        }
        PlantedDefect.expectDetected("a local type moved when its host stays", sourceLocation: #_sourceLocation) {
            Self.checkMove(taken, original: original, edit: edit)
        }
    }

    @Test("a planted defect's block fails movingADeclarationKeepsTheBlock's law: a module-level list backwards")
    func moveListOrderDefectsDetected() {
        let edit = Self.nestingParentEdit()
        guard let (original, moved) = Self.moveMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let listed = Self.listingTwo(original, backwards: nil)

        #expect(Self.checkMove(Self.listingTwo(moved, backwards: nil), original: listed, edit: edit))
        #expect(Self.checkMove(Self.listingTwo(moved, backwards: Self.warningList), original: listed, edit: edit))
        for list in ["import pairs", "unresolved extensions"] {
            PlantedDefect.expectDetected("the \(list) backwards", sourceLocation: #_sourceLocation) {
                Self.checkMove(Self.listingTwo(moved, backwards: list), original: listed, edit: edit)
            }
        }
    }
}
