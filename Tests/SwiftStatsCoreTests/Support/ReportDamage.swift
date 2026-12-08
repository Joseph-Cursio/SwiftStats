//
//  ReportDamage.swift
//  SwiftStatsCoreTests
//
//  Damage to a stored report's bytes that its row's encoding doesn't show:
//  bytes that aren't raw DEFLATE, or a stream that inflates to its recorded
//  length but isn't a report's JSON. Both read as a damaged store,
//  `StoreError.corruptReport`, so a carry reading the report's warnings
//  refuses them as damaged held results (PRD §7.8).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// A way to damage a stored report's bytes.
enum ReportDamage: CaseIterable, CustomTestStringConvertible {
    /// Two bytes that aren't raw DEFLATE.
    case notDeflate
    /// A raw DEFLATE stream, at its own length, of text that isn't JSON.
    case notJSON

    /// The text `notJSON` deflates.
    private static let text = Data("not a report".utf8)

    /// What the damage is.
    var testDescription: String {
        switch self {
        case .notDeflate:
            "bytes that aren't raw DEFLATE"

        case .notJSON:
            "a stream at its own length that isn't JSON"
        }
    }

    /// The reason the damaged store gives for snapshot `id`'s report.
    func reason(id: Int64) -> String {
        switch self {
        case .notDeflate:
            "the bytes don't inflate as raw DEFLATE"

        case .notJSON:
            "the report of snapshot \(id)"
        }
    }

    /// Damages snapshot `id`'s report in the store at `url`.
    func apply(id: Int64, in url: URL) throws {
        let assignments: String
        switch self {
        case .notDeflate:
            assignments = "data = x'FFFF'"

        case .notJSON:
            let hex = try ReportCompression.deflate(Self.text).map { String(format: "%02x", $0) }.joined()
            assignments = "data = x'\(hex)', uncompressedLength = \(Self.text.count)"
        }
        try SnapshotHarness.sqlite(url, "UPDATE report SET \(assignments) WHERE snapshotId = \(id)")
    }
}
