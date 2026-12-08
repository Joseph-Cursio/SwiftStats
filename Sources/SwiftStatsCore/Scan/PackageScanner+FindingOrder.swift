//
//  PackageScanner+FindingOrder.swift
//  SwiftStatsCore
//
//  The order a scan report lists its findings in (PRD §7.16), which the
//  scan sorts them by and a report carrying a tool's findings sorts them
//  by again. It is a total order (decided 2026-12-02) that compares every
//  string by its UTF-8 bytes, never as a `String` (decided 2026-12-03),
//  so the list never depends on the order the tools gave their findings
//  in.
//

extension PackageScanner {
    /// Findings in a total order, so a list of them sorts the same
    /// whatever order it comes in (decided 2026-12-02): by first location
    /// (file, line, column; no location, a missing line and a missing
    /// column read as an empty file, line 0 and column 0 here), then tool,
    /// rule and message; then severity, kind (`census` before `defect`, by
    /// raw value), category and symbol, a missing one first; then every
    /// location in turn (`locationOrder(_:_:)`), a finding whose locations
    /// begin another's first. Every string compares by its UTF-8 bytes
    /// (decided 2026-12-03): the same order as `String`'s for NFC text,
    /// but two spellings of one text (an é as one scalar, or as an e and a
    /// combining accent) need not sort together. Two findings tie only
    /// when they are the same, byte for byte.
    static func findingOrder(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let left = lhs.locations.first
        let right = rhs.locations.first
        let leftFile = left?.file ?? ""
        let rightFile = right?.file ?? ""
        if leftFile.utf8.elementsEqual(rightFile.utf8) == false {
            return bytesBefore(leftFile, rightFile)
        }
        let leftPlace = (left?.line ?? 0, left?.column ?? 0)
        let rightPlace = (right?.line ?? 0, right?.column ?? 0)
        if leftPlace != rightPlace {
            return leftPlace < rightPlace
        }
        let names = [
            (lhs.tool, rhs.tool), (lhs.rule, rhs.rule), (lhs.message, rhs.message), (lhs.severity, rhs.severity),
            (lhs.kind.rawValue, rhs.kind.rawValue)
        ]
        for (one, other) in names where one.utf8.elementsEqual(other.utf8) == false {
            return bytesBefore(one, other)
        }
        for (one, other) in [(lhs.category, rhs.category), (lhs.symbol, rhs.symbol)]
        where sameBytes(one, other) == false {
            return missingFirst(one, other)
        }
        return lhs.locations.lexicographicallyPrecedes(rhs.locations, by: locationOrder)
    }

    /// Locations by file, line and column, a missing line or column first,
    /// then what they attach to (`file`, `function`, `type`, `unscanned`,
    /// by raw value) and owner, a missing one first, each string by its
    /// UTF-8 bytes: a total order, so two locations tie only when they are
    /// the same, byte for byte.
    private static func locationOrder(_ lhs: FindingLocation, _ rhs: FindingLocation) -> Bool {
        if lhs.file.utf8.elementsEqual(rhs.file.utf8) == false {
            return bytesBefore(lhs.file, rhs.file)
        }
        if lhs.line != rhs.line {
            return missingFirst(lhs.line, rhs.line)
        }
        if lhs.column != rhs.column {
            return missingFirst(lhs.column, rhs.column)
        }
        if lhs.attachedTo != rhs.attachedTo {
            return bytesBefore(lhs.attachedTo.rawValue, rhs.attachedTo.rawValue)
        }
        return missingFirst(lhs.owner, rhs.owner)
    }

    /// Whether `lhs`'s UTF-8 bytes come before `rhs`'s, lexicographically:
    /// how findings compare their strings, here and in the warning
    /// reader's order (`WarningReader`).
    static func bytesBefore(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
    }

    /// Whether `lhs` and `rhs` are both missing, or both present with the
    /// same UTF-8 bytes.
    private static func sameBytes(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case let (left?, right?):
            left.utf8.elementsEqual(right.utf8)

        case (nil, nil):
            true

        default:
            false
        }
    }

    /// Whether `lhs` comes before `rhs`, a missing string before any string
    /// and two strings by their UTF-8 bytes.
    private static func missingFirst(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case let (left?, right?):
            bytesBefore(left, right)

        case (nil, .some):
            true

        default:
            false
        }
    }

    /// Whether `lhs` comes before `rhs`, a missing number before any number
    /// and two numbers in their own order.
    private static func missingFirst(_ lhs: Int?, _ rhs: Int?) -> Bool {
        switch (lhs, rhs) {
        case let (left?, right?):
            left < right

        case (nil, .some):
            true

        default:
            false
        }
    }
}
