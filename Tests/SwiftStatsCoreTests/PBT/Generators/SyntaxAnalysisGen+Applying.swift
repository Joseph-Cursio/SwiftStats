//
//  SyntaxAnalysisGen+Applying.swift
//  SwiftStatsCoreTests
//
//  Puts a draw of `SyntaxAnalysisGen` into the fixed package's inputs: the
//  type records left out, `Book` keyed by file, and SwiftCodeMetrics'
//  edges, cycles and type references in place of its own. A `TypeReference`
//  has no public initialiser, so each is a copy of one of the package's
//  with its fields set. A function record's references can't be set at
//  all, so the record is written as JSON, changed there and read back; its
//  type's name is one of the four that both modules declare, so the code
//  is generic and never spells it.
//
//  A function's reference goes to one of the records of its slot's file,
//  the slots taking turns: which record holds it says only which file it
//  is in. The cycles are listed in no order the builder could keep: the
//  last member first, and the last cycle first.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore

extension SyntaxAnalysisGen {
    /// Why a draw couldn't be put into the package.
    enum Fault: Error {
        /// The package isn't as the draw takes it to be: it has no type
        /// reference to copy, or a record's JSON isn't an object.
        case unexpectedPackage
    }

    /// `harness`, the package's own inputs, with `draw`'s edits.
    static func applied(
        _ draw: BuilderJoinModel.Draw,
        to harness: SyntaxCouplingHarness
    ) throws -> SyntaxCouplingHarness {
        guard let module = harness.syntax.modules.first,
              let sample = module.analysis.types.flatMap(\.declarationTypeReferences).first else {
            throw Fault.unexpectedPackage
        }
        let copies = { (holds: (BuilderJoinModel.Reference) -> Bool) in
            draw.references.filter(holds).map { copy(of: sample, as: $0) }
        }
        var types: [TypeResult] = []
        for result in module.analysis.types {
            let path = result.key.path.joined(separator: ".")
            let isSplit = path == splitPath && draw.splitFiles.isEmpty == false
            let files: [String?] = isSplit ? draw.splitFiles : [nil]
            for file in files {
                let type = BuilderJoinModel.ModuleType(path: path, file: file)
                var edited = result
                edited.key = key(type)
                edited.declarationTypeReferences = copies { $0.holder == type }
                types.append(edited)
            }
        }
        var functions = module.analysis.functions
        for file in module.files {
            for (turn, place) in file.records.enumerated() {
                let held = copies { reference in
                    reference.holder == nil && base.slots[reference.slot].file == file.path
                        && reference.slot % file.records.count == turn
                }
                if held.isEmpty == false {
                    functions[place] = try holding(held, in: functions[place])
                }
            }
        }
        var edited = harness
        edited.editAnalysis(of: base.module) { analysis in
            analysis.types = types
            analysis.functions = functions
            analysis.typeEdges = draw.edges.map(coupling)
            analysis.typeCycles = cycles(of: draw)
        }
        let omitted = draw.omitted.map { base.records[$0] }
        edited.dropTypes { type in
            omitted.contains { $0.file == type.file && $0.line == type.range.start.line }
        }
        return edited
    }

    /// The components of `draw`'s edges, the last member and the last cycle
    /// first.
    private static func cycles(of draw: BuilderJoinModel.Draw) -> [[TypeKey]] {
        let model = BuilderJoinModel(base: base, draw: draw)
        let order = Array(model.moduleTypes.reversed())
        let places = model.reportedCycles.map { cycle in order.indices.filter { cycle.contains(order[$0]) } }
        return places.sorted { $0.lexicographicallyPrecedes($1) }.map { cycle in cycle.map { key(order[$0]) } }
    }

    /// `type`'s key in SwiftCodeMetrics.
    private static func key(_ type: BuilderJoinModel.ModuleType) -> TypeKey {
        TypeKey(module: base.module, path: type.path.split(separator: ".").map(String.init), file: type.file)
    }

    /// `edge` as SwiftCodeMetrics lists it.
    private static func coupling(_ edge: BuilderJoinModel.DrawnEdge) -> TypeCoupling {
        TypeCoupling(
            source: key(edge.source),
            target: key(edge.target),
            kinds: Set(edge.kinds),
            isWeakOrUnowned: edge.isWeakOrUnowned,
            targetClass: edge.targetClass,
            provenance: .syntax,
            resolution: .exact
        )
    }

    /// `sample` saying what `reference` does.
    private static func copy(of sample: TypeReference, as reference: BuilderJoinModel.Reference) -> TypeReference {
        var copy = sample
        copy.spelling = reference.spelling
        copy.utf8Offset = base.slots[reference.slot].offset
        copy.bucket = reference.bucket
        copy.target = reference.target.map(key)
        return copy
    }

    /// `record`, a function record of SwiftCodeMetrics', with `references`
    /// as its type references.
    private static func holding<Record: Codable>(
        _ references: [TypeReference],
        in record: Record
    ) throws -> Record {
        let encoder = JSONEncoder()
        let written = try JSONSerialization.jsonObject(with: encoder.encode(record))
        guard var object = written as? [String: Any], object["typeReferences"] != nil else {
            throw Fault.unexpectedPackage
        }
        object["typeReferences"] = try JSONSerialization.jsonObject(with: encoder.encode(references))
        return try JSONDecoder().decode(Record.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
