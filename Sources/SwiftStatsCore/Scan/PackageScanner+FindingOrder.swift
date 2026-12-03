//
//  PackageScanner+FindingOrder.swift
//  SwiftStatsCore
//
//  The order a scan report lists its findings in (PRD §7.16), which the
//  scan sorts them by and a report carrying a tool's findings sorts them
//  by again.
//

extension PackageScanner {
    /// Findings by their first location, then tool, rule and message.
    static func findingOrder(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let left = lhs.locations.first
        let right = rhs.locations.first
        let leftPlace = (left?.file ?? "", left?.line ?? 0, left?.column ?? 0)
        let rightPlace = (right?.file ?? "", right?.line ?? 0, right?.column ?? 0)
        if leftPlace != rightPlace {
            return leftPlace < rightPlace
        }
        return (lhs.tool, lhs.rule, lhs.message) < (rhs.tool, rhs.rule, rhs.message)
    }
}
