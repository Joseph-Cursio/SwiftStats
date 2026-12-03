//
//  FindingOrderGen+Labels.swift
//  SwiftStatsCoreTests
//
//  The classes the finding-order law's antecedents fall in, for a drawn
//  list: pairs of findings equal, differing in one part only (each part,
//  a missing value against a present one, later locations one list
//  beginning the other), differing only in two parts compared in a row,
//  or distinct but alike in what the order compared before it was total
//  (first place, tool, rule and message); such a pair the shuffle swaps;
//  three such findings, all different; pairs `==` reads as equal that
//  spell one string differently; and pairs the order first tells apart by
//  a string `String` compares neither less, greater nor equal.
//

@testable import SwiftStatsCore

extension FindingOrderGen {
    /// What the law counts when two listed findings are the same, byte
    /// for byte.
    static let equalPair = "a pair equal"
    /// What it counts when two distinct findings are alike in first place,
    /// tool, rule and message.
    static let tiedPair = "a pair distinct, alike in first place, tool, rule and message"
    /// What it counts when the shuffle swaps such a pair.
    static let swappedTie = "a tied pair the shuffle swaps"
    /// What it counts when three findings are alike in first place, tool,
    /// rule and message, all different.
    static let tiedChain = "three tied findings, all different"
    /// What it counts when two findings differ in one part only, a missing
    /// value against a present one.
    static let missingOnly = "a pair differing only in a value one of them is missing"
    /// What it counts when two findings differ only in their later
    /// locations, one list beginning the other.
    static let prefixOnly = "a pair differing only in later locations, one list beginning the other"
    /// What it counts when two findings differ in two parts the order
    /// compares one after the other, and only those.
    static let adjacentPair = "a pair differing only in two parts compared in a row"
    /// The part two findings differ in when only one has a location.
    static let presence = "presence of a location"
    /// The parts two findings compared in a row differ in.
    static let pairLength = 2
    /// The smallest chain the law's transitivity needs.
    static let chainLength = 3

    /// What the law counts when two findings differ only in `part`.
    static func onlyIn(_ part: String) -> String {
        "a pair differing only in the \(part)"
    }

    /// What the law counts when `==` reads two findings as equal and only
    /// `part` is spelled differently.
    static func spelledOnlyIn(_ part: String) -> String {
        "a pair alike but for the spelling of the \(part)"
    }

    /// What the law counts when the first part the order finds two
    /// findings differ in is `part`, whose strings `String` compares
    /// neither less, greater nor equal.
    static func unorderedFirstIn(_ part: String) -> String {
        "a pair first differing in the \(part), which String orders neither way"
    }

    /// `finding`'s strings as UTF-8 bytes, each with the part it is in:
    /// tool, rule, message, severity, category and symbol (a missing one
    /// empty), then each location's file and owner (the first location's
    /// in their own parts, the others' in the later locations).
    static func spelledParts(_ finding: Finding) -> [(part: Step, bytes: [UInt8])] {
        let fields: [(Step, String)] = [
            (.tool, finding.tool), (.rule, finding.rule), (.message, finding.message), (.severity, finding.severity),
            (.category, finding.category ?? ""), (.symbol, finding.symbol ?? "")
        ]
        let places = finding.locations.enumerated().flatMap { index, location in
            [(index == 0 ? Step.file : .later, location.file), (index == 0 ? Step.owner : .later, location.owner ?? "")]
        }
        return (fields + places).map { ($0.0, Array($0.1.utf8)) }
    }

    /// `finding`'s strings in `spelledParts(_:)`'s order, a missing one
    /// empty, for comparing their UTF-8 bytes.
    static func spellings(_ finding: Finding) -> [String] {
        let fields = [
            finding.tool, finding.rule, finding.message, finding.severity, finding.category ?? "", finding.symbol ?? ""
        ]
        return fields + finding.locations.flatMap { location in [location.file, location.owner ?? ""] }
    }

    /// Whether `lhs` and `rhs` are the same finding byte for byte: `==`
    /// reads them as equal and every string is spelled alike.
    static func sameSpelling(_ lhs: Finding, _ rhs: Finding) -> Bool {
        lhs == rhs && zip(spellings(lhs), spellings(rhs)).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    /// The parts whose strings `lhs` and `rhs`, two findings `==` reads as
    /// equal, spell differently, each once.
    static func respelledParts(_ lhs: Finding, _ rhs: Finding) -> [String] {
        let parts = zip(spelledParts(lhs), spelledParts(rhs)).filter { $0.bytes != $1.bytes }.map(\.0.part)
        return Array(Set(parts.map(partName))).sorted()
    }

    /// The name of the part `step` changes: its case's name, the later
    /// locations spelled out.
    static func partName(_ step: Step) -> String {
        step == .later ? "later locations" : "\(step)"
    }

    /// The parts `lhs` and `rhs` differ in, as `==` reads each: the
    /// finding's fields, then the first location's (or its presence),
    /// then the later locations, by `partName(_:)`.
    static func differingParts(_ lhs: Finding, _ rhs: Finding) -> [String] {
        var parts = [
            (lhs.tool != rhs.tool, Step.tool), (lhs.rule != rhs.rule, .rule), (lhs.message != rhs.message, .message),
            (lhs.severity != rhs.severity, .severity), (lhs.kind != rhs.kind, .kind),
            (lhs.category != rhs.category, .category), (lhs.symbol != rhs.symbol, .symbol),
            (Array(lhs.locations.dropFirst()) != Array(rhs.locations.dropFirst()), .later)
        ]
        .filter(\.0)
        .map { partName($0.1) }
        switch (lhs.locations.first, rhs.locations.first) {
        case let (left?, right?):
            parts += [
                (left.file != right.file, Step.file), (left.line != right.line, .line),
                (left.column != right.column, .column), (left.attachedTo != right.attachedTo, .attachedTo),
                (left.owner != right.owner, .owner)
            ]
            .filter(\.0)
            .map { partName($0.1) }

        case (nil, nil):
            break

        default:
            parts.append(presence)
        }
        return parts
    }

    /// What the order compared before it was total: the first place (an
    /// empty file, line 0 and column 0 for a missing one), tool, rule and
    /// message.
    static func formerKey(_ finding: Finding) -> [String] {
        let first = finding.locations.first
        return [
            first?.file ?? "", String(first?.line ?? 0), String(first?.column ?? 0),
            finding.tool, finding.rule, finding.message
        ]
    }

    /// Whether `lhs` and `rhs`, which differ in `parts`
    /// (`differingParts(_:_:)`), differ in one part only, a missing value
    /// against a present one.
    static func differOnlyByMissing(_ lhs: Finding, _ rhs: Finding, parts: [String]) -> Bool {
        guard parts.count == 1 else {
            return false
        }
        let left = lhs.locations.first
        let right = rhs.locations.first
        return [
            (lhs.category == nil) != (rhs.category == nil), (lhs.symbol == nil) != (rhs.symbol == nil),
            (left?.line == nil) != (right?.line == nil), (left?.column == nil) != (right?.column == nil),
            (left?.owner == nil) != (right?.owner == nil)
        ]
        .contains(true)
    }

    /// Whether `lhs` and `rhs`, which differ in `parts`, differ only in
    /// their later locations, one list beginning the other.
    static func differOnlyByPrefix(_ lhs: Finding, _ rhs: Finding, parts: [String]) -> Bool {
        guard parts == [partName(.later)] else {
            return false
        }
        let (shorter, longer) = lhs.locations.count < rhs.locations.count
            ? (lhs.locations, rhs.locations)
            : (rhs.locations, lhs.locations)
        return longer.starts(with: shorter)
    }

    /// Whether `parts` are two parts the order compares one after the
    /// other.
    static func isAdjacent(_ parts: [String]) -> Bool {
        let names = comparedParts.map(partName)
        guard parts.count == pairLength,
              let first = names.firstIndex(of: parts[0]),
              let second = names.firstIndex(of: parts[1]) else {
            return false
        }
        return abs(first - second) == 1
    }

    /// The classes the law's antecedents fall in for `drawn`.
    static func orderLabels(of drawn: Drawn) -> [String] {
        let findings = drawn.findings
        let keys = findings.map(formerKey)
        var labels: Set<String> = []
        for first in findings.indices {
            for second in findings.indices where first < second {
                let tied = keys[first] == keys[second]
                labels.formUnion(pairLabels(findings[first], findings[second], tied: tied, drawn: drawn))
            }
        }
        for key in Set(keys) {
            let tied = Set(findings.indices.filter { keys[$0] == key }.map { findings[$0] })
            if tied.count >= chainLength {
                labels.insert(tiedChain)
            }
        }
        return labels.sorted()
    }

    /// The classes the pair `lhs` and `rhs`, `lhs` built first, falls in;
    /// `tied` says whether their `formerKey(_:)`s are equal.
    static func pairLabels(_ lhs: Finding, _ rhs: Finding, tied: Bool, drawn: Drawn) -> [String] {
        let parts = differingParts(lhs, rhs)
        var labels: [String] = []
        if parts.isEmpty {
            labels += spellingLabels(lhs, rhs)
        }
        if parts.count == 1 {
            labels.append(onlyIn(parts[0]))
        }
        if let first = firstDifference(lhs, rhs), stringOrdersNeither(lhs, rhs, in: first) {
            labels.append(unorderedFirstIn(partName(first)))
        }
        if isAdjacent(parts) {
            labels.append(adjacentPair)
        }
        if differOnlyByMissing(lhs, rhs, parts: parts) {
            labels.append(missingOnly)
        }
        if differOnlyByPrefix(lhs, rhs, parts: parts) {
            labels.append(prefixOnly)
        }
        if parts.isEmpty == false, tied {
            labels.append(tiedPair)
            let left = drawn.shuffled.firstIndex(of: lhs)
            let right = drawn.shuffled.lastIndex(of: rhs)
            if let left, let right, right < left {
                labels.append(swappedTie)
            }
        }
        return labels
    }

    /// The classes the pair `lhs` and `rhs`, two findings `==` reads as
    /// equal, falls in: the same byte for byte, or one part spelled
    /// differently.
    static func spellingLabels(_ lhs: Finding, _ rhs: Finding) -> [String] {
        let respelled = respelledParts(lhs, rhs)
        if respelled.isEmpty {
            return [equalPair]
        }
        return respelled.count == 1 ? [spelledOnlyIn(respelled[0])] : []
    }

    /// The first part, in the order `findingOrder`'s doc reads them up to
    /// the first location's owner, in which `lhs` and `rhs` differ byte for
    /// byte: the first place (an empty file, line 0 and column 0 for a
    /// missing one), tool, rule, message, severity, kind, category and
    /// symbol, then the first location's line, column, what it attaches
    /// to and owner. Nil when they differ in none of those.
    static func firstDifference(_ lhs: Finding, _ rhs: Finding) -> Step? {
        let (left, right) = (lhs.locations.first, rhs.locations.first)
        let alike: [(Step, Bool)] = [
            (.file, sameBytes(left?.file ?? "", right?.file ?? "")), (.line, (left?.line ?? 0) == (right?.line ?? 0)),
            (.column, (left?.column ?? 0) == (right?.column ?? 0)), (.tool, sameBytes(lhs.tool, rhs.tool)),
            (.rule, sameBytes(lhs.rule, rhs.rule)), (.message, sameBytes(lhs.message, rhs.message)),
            (.severity, sameBytes(lhs.severity, rhs.severity)), (.kind, lhs.kind == rhs.kind),
            (.category, sameBytes(lhs.category, rhs.category)), (.symbol, sameBytes(lhs.symbol, rhs.symbol)),
            (.line, left?.line == right?.line), (.column, left?.column == right?.column),
            (.attachedTo, left?.attachedTo == right?.attachedTo), (.owner, sameBytes(left?.owner, right?.owner))
        ]
        return alike.first { $0.1 == false }?.0
    }

    /// Whether `lhs` and `rhs` are both missing, or both present with the
    /// same UTF-8 bytes.
    static func sameBytes(_ lhs: String?, _ rhs: String?) -> Bool {
        guard let lhs, let rhs else {
            return lhs == nil && rhs == nil
        }
        return lhs.utf8.elementsEqual(rhs.utf8)
    }

    /// Whether `part` is the first location's file, the message, the
    /// category, the symbol or the first location's owner, and `lhs`'s
    /// and `rhs`'s strings there are both present and different, but
    /// `String` compares neither less than the other.
    static func stringOrdersNeither(_ lhs: Finding, _ rhs: Finding, in part: Step) -> Bool {
        let strings: (String?, String?) = switch part {
        case .file:
            (lhs.locations.first?.file, rhs.locations.first?.file)

        case .message:
            (lhs.message, rhs.message)

        case .owner:
            (lhs.locations.first?.owner, rhs.locations.first?.owner)

        case .category:
            (lhs.category, rhs.category)

        case .symbol:
            (lhs.symbol, rhs.symbol)

        default:
            (nil, nil)
        }
        guard let one = strings.0, let other = strings.1 else {
            return false
        }
        return one != other && (one < other) == false && (other < one) == false
    }
}
