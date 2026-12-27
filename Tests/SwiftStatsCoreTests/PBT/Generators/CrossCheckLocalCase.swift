//
//  CrossCheckLocalCase.swift
//  SwiftStatsCoreTests
//
//  The input of the property about family group (d) of
//  `CrossCheckCauses`: local types' stored properties.
//  Its description shows that part of the world.
//

@testable import SwiftStatsCore
import Testing

/// A world with causes of family group (d).
struct CrossCheckLocalCase: CustomTestStringConvertible, Sendable {
    /// The world and its causes.
    let planting: CrossCheckPlanting

    /// The causes, the targets, and where each type record lies.
    var testDescription: String {
        let records = planting.world.records.map { record in
            let range = record.range
            let marks = (record.isExtension ? "extension " : "") + (record.isLocal ? "local " : "")
            return "\(marks)\(record.module)/\(record.name) in \(record.file) from \(range.start.line):"
                + "\(range.start.column) to \(range.end.line):\(range.end.column)"
        }
        return "\(planting.causes); targets \(planting.targets); records \(records.joined(separator: ", "))"
    }
}
