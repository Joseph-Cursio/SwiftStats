//
//  FindingOrderPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  The finding-order law's meta-test (design D15): each planted defect's
//  ordering, fed to the law's check on the tie examples' findings sorted
//  from their reversed order, is detected.
//

@testable import SwiftStatsCore
import Testing

/// The finding-order law's planted defects.
extension FindingOrderPBT {
    /// The order before 2026-12-02: first place, then tool, rule and
    /// message, ties left as they come.
    static func formerOrder(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let left = lhs.locations.first
        let right = rhs.locations.first
        let leftPlace = (left?.file ?? "", left?.line ?? 0, left?.column ?? 0)
        let rightPlace = (right?.file ?? "", right?.line ?? 0, right?.column ?? 0)
        if leftPlace != rightPlace {
            return leftPlace < rightPlace
        }
        return (lhs.tool, lhs.rule, lhs.message) < (rhs.tool, rhs.rule, rhs.message)
    }

    /// The order with kind compared before severity: `findingOrder` where
    /// two findings differ in first place, tool, rule or message, then
    /// kind and severity by their bytes, then `findingOrder` again.
    static func kindBeforeSeverity(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let former = { (finding: Finding) in FindingOrderGen.formerKey(finding).map { Array($0.utf8) } }
        if former(lhs) != former(rhs) {
            return PackageScanner.findingOrder(lhs, rhs)
        }
        let left = [lhs.kind.rawValue, lhs.severity].map { Array($0.utf8) }
        let right = [rhs.kind.rawValue, rhs.severity].map { Array($0.utf8) }
        if left != right {
            return left.lexicographicallyPrecedes(right) { $0.lexicographicallyPrecedes($1) }
        }
        return PackageScanner.findingOrder(lhs, rhs)
    }

    /// The order before 2026-12-03, as its code read: each part as now,
    /// but every string compared as a `String`, and only findings `==`
    /// reads as equal by their strings' UTF-8 bytes, in the order that
    /// code read them (`FindingOrderGen.spellings(_:)`: tool, rule,
    /// message, severity, category and symbol, then each location's file
    /// and owner, a missing one empty).
    static func stringsThenBytes(_ lhs: Finding, _ rhs: Finding) -> Bool {
        if lhs == rhs {
            let pairs = zip(FindingOrderGen.spellings(lhs), FindingOrderGen.spellings(rhs))
            let differing = pairs.first { $0.utf8.elementsEqual($1.utf8) == false }
            return differing.map { bytesBefore($0, $1) } ?? false
        }
        let left = lhs.locations.first
        let right = rhs.locations.first
        let leftPlace = (left?.file ?? "", left?.line ?? 0, left?.column ?? 0)
        let rightPlace = (right?.file ?? "", right?.line ?? 0, right?.column ?? 0)
        if leftPlace != rightPlace {
            return leftPlace < rightPlace
        }
        let leftNames = (lhs.tool, lhs.rule, lhs.message, lhs.severity, lhs.kind.rawValue)
        let rightNames = (rhs.tool, rhs.rule, rhs.message, rhs.severity, rhs.kind.rawValue)
        if leftNames != rightNames {
            return leftNames < rightNames
        }
        for (one, other) in [(lhs.category, rhs.category), (lhs.symbol, rhs.symbol)] where one != other {
            return missingBefore(one, other, by: <)
        }
        return lhs.locations.lexicographicallyPrecedes(rhs.locations) { one, other in
            if one.file != other.file {
                return one.file < other.file
            }
            for (first, second) in [(one.line, other.line), (one.column, other.column)] where first != second {
                return missingBefore(first, second, by: <)
            }
            if one.attachedTo != other.attachedTo {
                return one.attachedTo.rawValue < other.attachedTo.rawValue
            }
            return missingBefore(one.owner, other.owner, by: <)
        }
    }

    /// The order with the locations' strings compared as `String`s, not
    /// bytes, where nothing else tells two findings apart: findings `==`
    /// reads as equal whose finding fields are spelled alike tie.
    static func locationSpellingUnread(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let fields = { (finding: Finding) in
            let strings = [finding.tool, finding.rule, finding.message, finding.severity]
            return (strings + [finding.category ?? "", finding.symbol ?? ""]).map { Array($0.utf8) }
        }
        if lhs == rhs, fields(lhs) == fields(rhs) {
            return false
        }
        return PackageScanner.findingOrder(lhs, rhs)
    }

    /// Whether the check detects `isBefore` on `plantedInput()` sorted from
    /// its order and from its reversed order.
    static func checkPlanted(_ isBefore: (Finding, Finding) -> Bool) -> Bool {
        let findings = plantedInput()
        return checkOrder(
            findings,
            before: ordering(findings, by: isBefore),
            sorted: findings.sorted(by: isBefore),
            resorted: findings.reversed().sorted(by: isBefore)
        )
    }

    /// `finding` with only its first location.
    static func firstLocationOnly(_ finding: Finding) -> Finding {
        Finding(
            tool: finding.tool,
            rule: finding.rule,
            category: finding.category,
            kind: finding.kind,
            severity: finding.severity,
            message: finding.message,
            symbol: finding.symbol,
            locations: Array(finding.locations.prefix(1))
        )
    }

    /// `finding` with no location's owner.
    static func ownersDropped(_ finding: Finding) -> Finding {
        Finding(
            tool: finding.tool,
            rule: finding.rule,
            category: finding.category,
            kind: finding.kind,
            severity: finding.severity,
            message: finding.message,
            symbol: finding.symbol,
            locations: finding.locations.map { location in
                FindingLocation(
                    file: location.file,
                    line: location.line,
                    column: location.column,
                    attachedTo: location.attachedTo,
                    owner: nil
                )
            }
        )
    }

    /// The order with the first location left out of the comparison of
    /// every location: what it attaches to and its owner unread.
    static func firstLocationSkipped(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let order = PackageScanner.findingOrder
        let left = Finding(
            tool: lhs.tool,
            rule: lhs.rule,
            category: lhs.category,
            kind: lhs.kind,
            severity: lhs.severity,
            message: lhs.message,
            symbol: lhs.symbol,
            locations: Array(lhs.locations.prefix(1).map(Self.placeOnly) + lhs.locations.dropFirst())
        )
        let right = Finding(
            tool: rhs.tool,
            rule: rhs.rule,
            category: rhs.category,
            kind: rhs.kind,
            severity: rhs.severity,
            message: rhs.message,
            symbol: rhs.symbol,
            locations: Array(rhs.locations.prefix(1).map(Self.placeOnly) + rhs.locations.dropFirst())
        )
        return order(left, right)
    }

    /// `location` with only its place: attached to its file, no owner.
    static func placeOnly(_ location: FindingLocation) -> FindingLocation {
        FindingLocation(
            file: location.file,
            line: location.line,
            column: location.column,
            attachedTo: .file,
            owner: nil
        )
    }

    /// `finding` with a missing category read as one past any other.
    static func categoryLast(_ finding: Finding) -> Finding {
        Finding(
            tool: finding.tool,
            rule: finding.rule,
            category: finding.category ?? "\u{10FFFF}",
            kind: finding.kind,
            severity: finding.severity,
            message: finding.message,
            symbol: finding.symbol,
            locations: finding.locations
        )
    }

    @Test("a planted defect's ordering fails the finding-order law")
    func orderDefectsDetected() {
        let order = PackageScanner.findingOrder

        PlantedDefect.expectDetected("the order before 2026-12-02", sourceLocation: #_sourceLocation) {
            Self.checkPlanted(Self.formerOrder)
        }
        PlantedDefect.expectDetected("the order before 2026-12-03", sourceLocation: #_sourceLocation) {
            Self.checkPlanted(Self.stringsThenBytes)
        }
        PlantedDefect.expectDetected("< read as <=", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { order($1, $0) == false }
        }
        PlantedDefect.expectDetected("the order reversed", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { order($1, $0) }
        }
        PlantedDefect.expectDetected("kind compared before severity", sourceLocation: #_sourceLocation) {
            Self.checkPlanted(Self.kindBeforeSeverity)
        }
        PlantedDefect.expectDetected("a missing category last", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { order(Self.categoryLast($0), Self.categoryLast($1)) }
        }
        PlantedDefect.expectDetected("the later locations left out", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { order(Self.firstLocationOnly($0), Self.firstLocationOnly($1)) }
        }
        PlantedDefect.expectDetected("the first location's other fields unread", sourceLocation: #_sourceLocation) {
            Self.checkPlanted(Self.firstLocationSkipped)
        }
        PlantedDefect.expectDetected("a location's owner left out", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { order(Self.ownersDropped($0), Self.ownersDropped($1)) }
        }
        PlantedDefect.expectDetected("the strings' spelling left out", sourceLocation: #_sourceLocation) {
            Self.checkPlanted { $0 != $1 && order($0, $1) }
        }
        PlantedDefect.expectDetected("the locations' spelling left out", sourceLocation: #_sourceLocation) {
            Self.checkPlanted(Self.locationSpellingUnread)
        }
    }
}
