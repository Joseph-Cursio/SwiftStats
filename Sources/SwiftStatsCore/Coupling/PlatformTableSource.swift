//
//  PlatformTableSource.swift
//  SwiftStatsCore
//
//  Where a scan takes SwiftCodeMetrics' platform table from (M7b, design
//  §1.4). SwiftStats never evaluates `PlatformTable.bundled`, whose bundle
//  accessor traps when the resource bundle isn't beside the binary: it
//  finds and decodes `PlatformTable.json` itself (`PlatformTableLocator`).
//

import Foundation
import SwiftCodeMetrics

/// The source of the platform table a scan passes to SwiftCodeMetrics.
enum PlatformTableSource: Sendable {
    /// `located`'s search over these directories, in order.
    case candidates([URL])
    /// The table in this JSON file.
    case file(URL)
    /// The directories SwiftPM's generated bundle accessor tries, and the
    /// products folder beside the image SwiftStatsCore is linked into: the
    /// default, which the command uses.
    case located
    /// This table.
    case table(PlatformTable)
}
