//
//  FunctionOutput.swift
//  coupling-probe
//
//  One module-pass record with the file the probe's own per-file loop gives
//  it: position, kind, coupling status, fan-out, parameters, common
//  coupling and type references (design §10.2).
//

import SwiftCodeMetrics

/// A function record and its file.
struct FunctionOutput: Encodable {
    /// The record's index in the module's array.
    let index: Int
    /// The file, relative to the package root, in NFC.
    let file: String
    /// The record's key, with the module SwiftCodeMetrics was given.
    let key: MemberKey
    /// The enclosing record's key.
    let parentKey: MemberKey?
    /// SwiftCodeMetrics' raw kind.
    let kind: String
    /// SwiftStats' kind for it; nil for property initialisers.
    let swiftStatsKind: String?
    /// The readable name.
    let name: String
    /// The span in tree bytes.
    let range: ByteRange
    /// The span in lines and columns of the tree (no byte order mark).
    let lines: LineRange?
    /// The scores.
    let complexity: ComplexityOutput
    /// The raw coupling status.
    let couplingStatus: String
    /// Parameter counts, when the record has a parameter list.
    let parameters: ParameterCounts?
    /// Fan-out, after the module pass.
    let fanOut: FanOutOutput?
    /// Globals, statics and singletons, after the module pass.
    let commonCoupling: CommonCoupling?
    /// Type names in the signature and body, resolved.
    let typeReferences: [TypeReference]

    /// The output for `record`, the `index`th of its module, in `file`.
    init(_ record: FunctionRecord, index: Int, file: String) {
        self.index = index
        self.file = file
        key = record.key
        parentKey = record.parentKey
        kind = record.kind.rawValue
        swiftStatsKind = record.kind.swiftStatsKind
        name = record.name
        range = record.range
        lines = record.lines
        complexity = ComplexityOutput(record.complexity)
        couplingStatus = record.couplingStatus.rawValue
        parameters = record.parameters
        fanOut = record.fanOut.map(FanOutOutput.init)
        commonCoupling = record.commonCoupling
        typeReferences = record.typeReferences
    }
}
