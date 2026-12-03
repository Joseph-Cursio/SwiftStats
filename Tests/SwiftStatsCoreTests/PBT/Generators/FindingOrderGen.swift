//
//  FindingOrderGen.swift
//  SwiftStatsCoreTests
//
//  Lists of findings for the finding-order law, each with the same list
//  shuffled. `PackageScanner.findingOrder` compares the first location,
//  then tool, rule and message, then severity, kind, category, symbol and
//  every location, so the first part two findings differ in decides;
//  independent findings almost always differ early, which leaves the
//  later parts unchecked. So three source findings are drawn from small
//  pools (a missing category, symbol, line, column or owner among them,
//  and findings with no location), the list starts with the first, and
//  each later finding is one already listed with one step: the same
//  finding, or one part taken from a source, and half the time the part
//  the order compares next too. Two findings then often differ in one
//  part, two parts in a row, or none, and each part's place in the order
//  is reached. The file, message, category, symbol and owner pools each
//  hold one text spelled two ways (an é precomposed and decomposed),
//  which `==` reads as equal, and beside them a longer precomposed text
//  that `String` compares with the decomposed one as neither less,
//  greater nor equal (on this runtime); the order reads every string by
//  its UTF-8 bytes, which order both. One step takes only the second
//  location's file, so findings alike but for a later file come often
//  enough to tell that a later location's file is read by its bytes too.
//  The tool, rule and severity pools stay ASCII, as real tools, rules
//  and severities are; `ScannerRobustnessTests` spells each of those
//  three ways in an example. The engine has no `flatMap`, so the
//  sources, the steps and the shuffle's keys are all drawn up front.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Generators of findings lists with deliberate ties, for the
/// finding-order law.
enum FindingOrderGen {
    /// How a listed finding differs from the one it was stepped from.
    enum Step: CaseIterable, Sendable {
        /// What the first location attaches to, from a source.
        case attachedTo
        /// The category, from a source.
        case category
        /// The first location's column, from a source.
        case column
        /// The first location's file, from a source.
        case file
        /// The kind, from a source.
        case kind
        /// The locations after the first, from a source.
        case later
        /// The second location's file, from the source's first location.
        case laterFile
        /// The first location's line, from a source.
        case line
        /// The message, from a source.
        case message
        /// The first location's owner, from a source.
        case owner
        /// The rule, from a source.
        case rule
        /// No change: the same finding again.
        case same
        /// The severity, from a source.
        case severity
        /// The symbol, from a source.
        case symbol
        /// The tool, from a source.
        case tool
    }

    /// One later finding of a list: which listed finding it steps from,
    /// how, and which source the changed parts come from.
    struct Entry: Sendable {
        /// The listed finding it steps from, modulo the list's length so far.
        let parent: Int
        /// The step.
        let step: Step
        /// Whether the part the order compares next is taken too.
        let alsoNext: Bool
        /// The source the changed parts come from.
        let source: Int
    }

    /// The finding-order law's input: findings and the same findings in
    /// another order.
    struct Drawn: Sendable, CustomTestStringConvertible {
        /// The findings, in the order built.
        let findings: [Finding]
        /// The same findings, shuffled.
        let shuffled: [Finding]

        /// Each finding on its own line, in built order, then the
        /// shuffle's order as indices into it, in ASCII (`PBTTrace.ascii`).
        var testDescription: String {
            let order = shuffled.map { listed in
                findings.firstIndex { FindingOrderGen.sameSpelling($0, listed) }.map(String.init) ?? "?"
            }
            let rows = findings.enumerated().map { "\($0.offset): " + FindingOrderGen.describe($0.element) }
            return PBTTrace.ascii((rows + ["shuffled: " + order.joined(separator: " ")]).joined(separator: "\n"))
        }
    }

    /// Files a location may be in: the empty one ties with no location,
    /// two of the accented ones spell one path two ways, and `String`
    /// compares the decomposed one and the one ending in "s" neither less,
    /// greater nor equal; each accented one is listed twice, so a pair of
    /// either kind comes often enough for the law to tell a file's bytes
    /// are read, first location or later.
    static let files = [
        "", "Sources/A.swift", "Sources/caf\u{E9}", "Sources/cafe\u{301}", "Sources/caf\u{E9}s", "Sources/caf\u{E9}",
        "Sources/cafe\u{301}", "Sources/caf\u{E9}s"
    ]
    /// Lines a location may have: missing, line 0 (which ties with a
    /// missing one in the first place), and two others.
    static let lines: [Int?] = [nil, 0, 1, Int.max]
    /// Columns a location may have.
    static let columns: [Int?] = [nil, 0, 1]
    /// Owners a location may have: two spell one name two ways, each
    /// listed three times so two owners alike but for their spelling come
    /// often enough for the law to tell the locations' bytes are read, and
    /// `String` compares the decomposed one and the last neither less,
    /// greater nor equal.
    static let owners: [String?] = [
        nil, "Lib::f()", "Lib::caf\u{E9}", "Lib::cafe\u{301}", "Lib::caf\u{E9}", "Lib::cafe\u{301}", "Lib::caf\u{E9}",
        "Lib::cafe\u{301}", "Lib::caf\u{E9}s"
    ]
    /// Tools a finding may be of.
    static let tools = ["swiftlint", "swiftprojectlint"]
    /// Rules a finding may have.
    static let rules = ["a_rule", "b_rule"]
    /// Messages a finding may have: two spell one text two ways, an é
    /// precomposed (U+00E9) and an e with a combining acute (U+0301), and
    /// `String` compares the second of those and the last neither less,
    /// greater nor equal.
    static let messages = ["m", "caf\u{E9}", "cafe\u{301}", "caf\u{E9}s"]
    /// Severities a finding may have.
    static let severities = ["error", "warning"]
    /// Categories a finding may have: missing, an ASCII one, and the
    /// message pool's three accented texts, the two spellings of "café"
    /// listed twice so a pair alike but for them comes often.
    static let categories: [String?] = [nil, "c", "caf\u{E9}", "cafe\u{301}", "caf\u{E9}", "cafe\u{301}", "caf\u{E9}s"]
    /// Symbols a finding may have (declaration names, which may hold an
    /// é either way): missing, an ASCII one, and the same accented texts
    /// as the categories.
    static let symbols: [String?] = [nil, "s", "caf\u{E9}", "cafe\u{301}", "caf\u{E9}", "cafe\u{301}", "caf\u{E9}s"]
    /// How many locations a source finding has (assumed: none, which
    /// ties with an empty file, one, and enough that a later one decides).
    static let locationCount = 0...3
    /// How many sources the parts come from (assumed: enough that a step
    /// often changes a part, few enough to tie often).
    static let sourceCount = 3
    /// How many findings follow the first (assumed: enough for chains of
    /// three alike findings, short enough to read when shrunk).
    static let entryCount = 1...7
    /// The longest list: the first finding and the most entries.
    static let longestList = entryCount.upperBound + 1
    /// The largest parent index drawn; taken modulo the list's length.
    static let largestParent = 63
    /// The share of steps that take the part the order compares next too,
    /// so two parts in a row differ often enough that swapping them in the
    /// order is caught.
    static let alsoNextRate: Float = 0.5
    /// The parts in the order `findingOrder` compares them: the first
    /// place, the finding's fields, the first location's other fields,
    /// then the later locations.
    static let comparedParts: [Step] = [
        .file, .line, .column, .tool, .rule, .message, .severity, .kind, .category, .symbol, .attachedTo, .owner, .later
    ]

    /// A location from the pools.
    static let location = zip(
        Pick.element(of: files),
        Pick.element(of: lines),
        Pick.element(of: columns),
        Pick.element(of: FindingTarget.allCases),
        Pick.element(of: owners)
    )
    .map { file, line, column, target, owner in
        FindingLocation(file: file, line: line, column: column, attachedTo: target, owner: owner)
    }

    /// A source finding from the pools.
    static let finding = zip(
        Pick.element(of: tools),
        Pick.element(of: rules),
        Pick.element(of: messages),
        Pick.element(of: severities),
        Pick.element(of: FindingKind.allCases),
        Pick.element(of: categories),
        Pick.element(of: symbols),
        location.array(of: locationCount)
    )
    .map { tool, rule, message, severity, kind, category, symbol, locations in
        Finding(
            tool: tool,
            rule: rule,
            category: category,
            kind: kind,
            severity: severity,
            message: message,
            symbol: symbol,
            locations: locations
        )
    }

    /// An entry: a parent, a step, each equally likely, whether the next
    /// part is taken too, and a source.
    static let entry = zip(
        Gen<Int>.value(in: 0...largestParent),
        Pick.element(of: Step.allCases),
        Gen.bool(alsoNextRate),
        Gen<Int>.value(in: 0..<sourceCount)
    )
    .map { parent, step, alsoNext, source in Entry(parent: parent, step: step, alsoNext: alsoNext, source: source) }

    /// The input: the sources, the entries, and a key per listed finding
    /// that orders the shuffle (ties by position).
    static let drawn = zip(
        finding.array(of: sourceCount...sourceCount),
        entry.array(of: entryCount),
        Gen<Int>.value(in: 0...Int.max).array(of: longestList...longestList)
    )
    .map { sources, entries, keys in
        let findings = built(sources: sources, entries: entries)
        // A shrink may shorten the keys (design D7); a missing key is 0.
        let key = { (index: Int) in index < keys.count ? keys[index] : 0 }
        let order = findings.indices.sorted { (key($0), $0) < (key($1), $1) }
        return Drawn(findings: findings, shuffled: order.map { findings[$0] })
    }

    /// The list `entries` build from `sources`: the first source, then
    /// each entry's parent after its step, and after the step on the part
    /// compared next when the entry says so. A source list a shrink
    /// emptied builds an empty list.
    static func built(sources: [Finding], entries: [Entry]) -> [Finding] {
        guard let first = sources.first else {
            return []
        }
        var list = [first]
        for drawnEntry in entries {
            let parent = list[drawnEntry.parent % list.count]
            let source = sources[drawnEntry.source % sources.count]
            let once = stepped(parent, by: drawnEntry.step, from: source)
            list.append(drawnEntry.alsoNext ? stepped(once, by: partAfter(drawnEntry.step), from: source) : once)
        }
        return list
    }

    /// The part the order compares after the one `step` changes; `same`
    /// after the last, and for `same` and `laterFile`.
    static func partAfter(_ step: Step) -> Step {
        guard let index = comparedParts.firstIndex(of: step), index + 1 < comparedParts.count else {
            return .same
        }
        return comparedParts[index + 1]
    }

    /// `finding` after `step`, the part it changes taken from `source`. A
    /// step on the first location changes nothing when either finding has
    /// none; `later` keeps the first location and takes the source's
    /// others, and changes nothing when `finding` has no location;
    /// `laterFile` puts the source's first file in the second location,
    /// and changes nothing when `finding` has fewer than two locations or
    /// the source none.
    static func stepped(_ finding: Finding, by step: Step, from source: Finding) -> Finding {
        Finding(
            tool: step == .tool ? source.tool : finding.tool,
            rule: step == .rule ? source.rule : finding.rule,
            category: step == .category ? source.category : finding.category,
            kind: step == .kind ? source.kind : finding.kind,
            severity: step == .severity ? source.severity : finding.severity,
            message: step == .message ? source.message : finding.message,
            symbol: step == .symbol ? source.symbol : finding.symbol,
            locations: steppedLocations(finding.locations, by: step, from: source.locations)
        )
    }

    /// `locations` after `step`, the part it changes taken from `others`.
    static func steppedLocations(
        _ locations: [FindingLocation],
        by step: Step,
        from others: [FindingLocation]
    ) -> [FindingLocation] {
        guard let first = locations.first else {
            return locations
        }
        if step == .later {
            return [first] + others.dropFirst()
        }
        guard let other = others.first else {
            return locations
        }
        if step == .laterFile {
            return locations.indices.map { index in
                let place = locations[index]
                return index != 1 ? place : FindingLocation(
                    file: other.file,
                    line: place.line,
                    column: place.column,
                    attachedTo: place.attachedTo,
                    owner: place.owner
                )
            }
        }
        let changed = FindingLocation(
            file: step == .file ? other.file : first.file,
            line: step == .line ? other.line : first.line,
            column: step == .column ? other.column : first.column,
            attachedTo: step == .attachedTo ? other.attachedTo : first.attachedTo,
            owner: step == .owner ? other.owner : first.owner
        )
        return [changed] + locations.dropFirst()
    }

    /// `finding`'s fields on one line, a missing one as `-`.
    static func describe(_ finding: Finding) -> String {
        let places = finding.locations.map { location in
            [
                location.file.debugDescription, location.line.map(String.init) ?? "-",
                location.column.map(String.init) ?? "-", location.attachedTo.rawValue, location.owner ?? "-"
            ]
            .joined(separator: ":")
        }
        return [
            finding.tool, finding.rule, finding.message, finding.severity, finding.kind.rawValue,
            finding.category ?? "-", finding.symbol ?? "-", "[" + places.joined(separator: ", ") + "]"
        ]
        .joined(separator: " ")
    }
}
