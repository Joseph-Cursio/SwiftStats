//
//  MarkdownIndex+CrossCheck.swift
//  SwiftStatsCore
//
//  The Build and index section's last part (M7b, design §8.5, O5, O6),
//  the cross-check of SwiftCodeMetrics' coupling against the index, read
//  only from the scan's stored `syntaxCoupling.crossCheck`. It prints
//  whether or not the build and index ran. When the two sides weren't
//  compared it gives the reason alone. Otherwise: the agreements per
//  family in one line; the item counts by kind, family and side, in the
//  kind list's order, with each kind's group and meaning (no total across
//  families, since a same-module edge and the referrer it implies are one
//  difference seen twice); what groups A–C and D mean; up to three
//  examples of each kind (not cut at `MarkdownList.limit`: the per-kind
//  cap bounds them, and a cut would drop the later kinds); an
//  instability to two places as in the Modules table, or in full when two
//  places can't tell its sides apart; the unclassified items, at most
//  `MarkdownList.limit` of them; and the values with no index counterpart.
//  Families are spelled as the JSON spells them. A report from before
//  M7b says so in one line.
//

extension MarkdownIndex {
    /// The examples printed per kind.
    static let examplesPerKind = 3
    /// The line a report whose scan predates M7b reads.
    static let crossCheckPredates = "Not compared: the snapshot predates M7b."
    /// The line under the counts table.
    static let groupsLine = "Groups A–C are differences of definition; group D (resolution and visibility) is where "
        + "the two readings disagree about the code."
    /// The line when no item is unclassified.
    static let noneUnclassified = "No difference is unclassified."

    /// The subsection's lines after its heading.
    static func crossCheck(_ scan: ScanReport) -> [String] {
        guard let block = scan.syntaxCoupling?.crossCheck else {
            return [crossCheckPredates]
        }
        if let reason = block.notCompared {
            return [reason.text]
        }
        let agreed = block.agreements.map { "\($0.family.rawValue) \($0.count)" }
        var lines = ["Agreements: " + agreed.joined(separator: ", ") + "."]
        lines += [""] + counts(block.countsBySide)
        lines += ["", groupsLine]
        lines += ["", "Examples:", ""] + examples(block.items)
        lines += ["", "Unclassified:", ""] + unclassified(block.items)
        let counterpartless = CrossCheckReport.noIndexCounterpart.joined(separator: ", ")
        return lines + ["", "Values with no index counterpart: \(counterpartless)."]
    }

    /// One row per kind, family and side with items, in that order.
    private static func counts(_ counts: [CrossCheckCount]) -> [String] {
        let header = ["Kind", "Side", "Group", "Meaning", "Family", "Count"]
        return MarkdownList.lines(counts, header: header, empty: "No difference between the two sides.") { count in
            [
                count.kind.rawValue,
                count.side?.rawValue ?? "—",
                count.kind.group,
                count.kind.meaning,
                count.family?.rawValue ?? "—",
                String(count.count)
            ]
        }
    }

    /// The first `examplesPerKind` items of each kind but `unclassified`,
    /// in item order, kinds in list order.
    private static func examples(_ items: [CrossCheckItem]) -> [String] {
        let byKind = Dictionary(grouping: items, by: \.kind)
        let chosen = CrossCheckKind.listed.filter { $0 != .unclassified }.flatMap { kind in
            (byKind[kind] ?? []).prefix(examplesPerKind)
        }
        var table = MarkdownTable(header: ["Kind", "Family", "Side", "Example"])
        table.rows = chosen.map { item in
            [item.kind.rawValue, item.family.rawValue, item.side?.rawValue ?? "—", describe(item)]
        }
        return table.lines(empty: "No classified difference.")
    }

    /// The unclassified items, at most `MarkdownList.limit`.
    private static func unclassified(_ items: [CrossCheckItem]) -> [String] {
        let left = items.filter { $0.kind == .unclassified }
        return MarkdownList.lines(left, header: ["Family", "Side", "Item"], empty: noneUnclassified) { item in
            [item.family.rawValue, item.side?.rawValue ?? "—", describe(item)]
        }
    }

    /// An item in one cell: an edge or referrer as `from → to` at its
    /// first `file:line`, a module pair, a module value on both sides, a
    /// cycle's first three members, or a test target's edge count.
    static func describe(_ item: CrossCheckItem) -> String {
        switch item.detail {
        case .indexPair(let pair):
            MarkdownCode.span("\(pair.fromModule) → \(pair.toModule)")

        case .syntaxPair(let pair):
            MarkdownCode.span("\(pair.fromModule) → \(pair.toModule)")

        case .moduleValue(let value):
            moduleValue(value)

        case .indexEdge(let edge):
            arrow(MarkdownTypeName.name(edge.source), edge.target, file: edge.file, line: edge.line)

        case .syntaxEdge(let edge):
            arrow(MarkdownTypeName.name(edge.source), edge.target, file: edge.file, line: edge.line)

        case .indexReferrer(let referrer):
            arrow(
                referrer.source.map(MarkdownTypeName.name) ?? MarkdownCode.span(referrer.fromContainer ?? ""),
                referrer.target,
                file: referrer.file,
                line: referrer.line
            )

        case .syntaxReferrer(let referrer):
            arrow(MarkdownTypeName.name(referrer.source), referrer.target, file: nil, line: nil)

        case let .cycle(cycle, _):
            members(cycle.members)

        case .testModule(let module):
            "\(MarkdownCode.span(module.module)): \(module.syntaxEdges) syntax edges"
        }
    }

    /// `from → to`, then ` at file:line` when there is a position.
    private static func arrow(_ from: String, _ target: CrossCheckEndpoint, file: String?, line: Int?) -> String {
        let place = file.map { " at \($0):\(line.map(String.init) ?? "—")" } ?? ""
        return "\(from) → \(MarkdownTypeName.name(target))\(place)"
    }

    /// A cycle's first `examplesPerKind` members, and how many more it has.
    private static func members(_ members: [CrossCheckEndpoint]) -> String {
        let named = members.prefix(examplesPerKind).map(MarkdownTypeName.name).joined(separator: ", ")
        let more = members.count - examplesPerKind
        return more > 0 ? "\(named) and \(more) more" : named
    }

    /// `` `M` value: syntax x, index y ``: a count as a whole number, an
    /// instability as the Modules table prints it, a dash for none.
    private static func moduleValue(_ value: CrossCheckItem.ModuleValue) -> String {
        let sides = value.value == CrossCheck.ratioValue
            ? ratios(value.syntax, value.index)
            : (syntax: countValue(value.syntax), index: countValue(value.index))
        return "\(MarkdownCode.span(value.module)) \(value.value): syntax \(sides.syntax), index \(sides.index)"
    }

    /// A count: whole numbers without a fraction, a dash for none.
    private static func countValue(_ value: Double?) -> String {
        value.map(MarkdownNumber.value) ?? "—"
    }

    /// Two instabilities to two places, as the Modules table prints them;
    /// in full (Swift's shortest exact form) when two places would print
    /// two different values alike; a dash for none.
    private static func ratios(_ syntax: Double?, _ index: Double?) -> (syntax: String, index: String) {
        let format = { (ratio: Double?) in ratio.map { String(format: MarkdownCoupling.instabilityFormat, $0) } ?? "—" }
        let short = (syntax: format(syntax), index: format(index))
        guard short.syntax == short.index, let left = syntax, let right = index, left != right else {
            return short
        }
        return (syntax: String(left), index: String(right))
    }
}
