//
//  MarkdownCoupling.swift
//  SwiftStatsCore
//
//  The report's Coupling (T0) section (M7b, design §8.5, D11), read only
//  from stored facts: the scan's `syntaxCoupling`, its `metrics` and the
//  module-scope roll-ups. First the SwiftCodeMetrics definitions the
//  values come from, saying when the platform table was missing; then the
//  module values per target, production targets first, with the import
//  pairs only conditional imports make; the syntax type cycles, saying how
//  many were left out (their stored numbers are kept); the ten
//  production types naming the most types of their module, and the ten
//  heaviest by weighted methods; the types whose members fall apart by
//  shared state (LCOM4 above 1), with how many have no LCOM4 and why; and
//  one line of totals. Every type list covers production nominal types
//  (extension groups and test targets' types left out), names them as M7
//  does (`MarkdownTypeName`) and prints at most `MarkdownList.limit` rows,
//  saying how many there are; the JSON lists all. There is no table per
//  function. A report from before M7b says so in one line.
//

import Foundation

/// Renders the Coupling (T0) section.
enum MarkdownCoupling {
    /// How many types the most coupled and heaviest lists show.
    static let topTypes = 10
    /// The line of a report whose scan predates M7b.
    static let predates = "Not collected: the snapshot predates M7b."
    /// What the first line adds when the platform table was missing.
    static let missingTable = "The platform table wasn't found beside swiftstats, so platform types counted as "
        + "external, and this scan's coupling doesn't compare with a scan that found it."
    /// The format of an instability, here and in the cross-check's
    /// examples.
    static let instabilityFormat = "%.2f"
    /// The empty cycles line when the syntax graph has no cycle at all.
    static let noCycles = "No type cycles in the syntax graph."
    /// The empty cycles line when every cycle was left out.
    static let noProductionCycles = "No type cycles among production types."

    /// The section's lines after its heading.
    static func render(_ scan: ScanReport) -> [String] {
        guard let syntax = scan.syntaxCoupling else {
            return [predates]
        }
        let types = production(syntax)
        var lines = [definitions(scan.metrics)]
        lines += ["", "Modules:", ""] + modules(scan) + conditional(syntax.moduleEdges)
        lines += ["", "Type cycles (syntax):", ""] + cycles(syntax, members: Set(types.map(\.identity)))
        lines += ["", "Most coupled types:", ""] + mostCoupled(types)
        lines += ["", "Heaviest types:", ""] + heaviest(types)
        lines += ["", "Types with LCOM4 > 1:", ""] + uncohesive(types)
        lines += ["", totals(syntax, types: types, scan: scan)]
        return lines
    }

    /// The production nominal types of `syntax`, in identity order: the
    /// population of every type list.
    static func production(_ syntax: SyntaxCouplingReport) -> [SyntaxTypeValues] {
        syntax.types.filter { $0.kindClass == .nominal && $0.isTest == false }
    }

    /// The SwiftCodeMetrics definitions, and the missing table's sentence.
    private static func definitions(_ metrics: MetricsInfo) -> String {
        let line = "SwiftCodeMetrics: coupling \(metrics.couplingDefinition ?? "—"), platform table "
            + "\(metrics.platformTable ?? "—"), swift-syntax \(metrics.swiftSyntax ?? "—")."
        return metrics.platformTable == PlatformTableLocator.missing.sdkVersion ? line + " " + missingTable : line
    }

    /// One row per target with module values: production targets, then
    /// test targets, each in NFC by name.
    private static func modules(_ scan: ScanReport) -> [String] {
        let tests = Set(scan.targets.filter(\.isTest).map(\.name))
        let valued = scan.rollups.filter { $0.scope == .module && $0.coupling?.module != nil }
            .sorted { lhs, rhs in
                let left = tests.contains(lhs.name)
                let right = tests.contains(rhs.name)
                return left == right ? NFC.precedes(lhs.name, rhs.name) : right
            }
        let header = ["Module", "Ce (all)", "Ce (package)", "Ca", "Ca (tests)", "I"]
        return MarkdownList.lines(valued, header: header, empty: "No module values.") { rollup in
            guard let values = rollup.coupling?.module else {
                return [rollup.name]
            }
            return [
                rollup.name,
                String(values.ceAll),
                String(values.cePackage),
                String(values.caDirect),
                String(values.caTests),
                values.instability.map { String(format: instabilityFormat, $0) } ?? "—"
            ]
        }
    }

    /// One line per import pair whose every import is conditional, with
    /// its conditions; nothing when there is none.
    private static func conditional(_ edges: [SyntaxModuleEdge]) -> [String] {
        let only = edges.filter { $0.facts > 0 && $0.conditionalFacts == $0.facts }
        guard only.isEmpty == false else {
            return []
        }
        let lines = only.prefix(MarkdownList.limit).map { edge in
            let conditions = edge.conditions.map(MarkdownCode.span).joined(separator: ", ")
            let pair = MarkdownCode.span("\(edge.fromModule) → \(edge.toModule)")
            return "- conditional: \(pair)" + (conditions.isEmpty ? "" : " (\(conditions))")
        }
        return [""] + lines + capNote(only.count)
    }

    /// One row per syntax cycle of production nominal types, by number,
    /// with its size and members; then, when cycles were left out, how
    /// many, since their numbers are missing from the table.
    private static func cycles(_ syntax: SyntaxCouplingReport, members: Set<SyntaxTypeIdentity>) -> [String] {
        let listed = syntax.typeCycles.filter { $0.members.allSatisfy(members.contains) }
        let omitted = syntax.typeCycles.count - listed.count
        let empty = omitted > 0 ? noProductionCycles : noCycles
        let lines = MarkdownList.lines(listed, header: ["Cycle", "Size", "Types"], empty: empty) { cycle in
            [
                String(cycle.number),
                String(cycle.members.count),
                cycle.members.map(MarkdownTypeName.name).joined(separator: ", ")
            ]
        }
        return lines + (omitted > 0 ? ["", omittedCycles(omitted, of: syntax.typeCycles.count)] : [])
    }

    /// The line saying `omitted` of `total` cycles aren't wholly of
    /// production nominal types and so aren't listed.
    static func omittedCycles(_ omitted: Int, of total: Int) -> String {
        "(cycles left out, not wholly of production types: \(omitted) of \(total); the JSON lists all)"
    }

    /// The types naming the most types of their module, most first, then
    /// in identity order.
    private static func mostCoupled(_ types: [SyntaxTypeValues]) -> [String] {
        let ranked = top(types.filter { $0.ceTotal > 0 }, by: \.ceTotal)
        let header = ["Type", "ce", "Concrete / protocol / view / namespace", "Ca (module)"]
        let empty = "No production type names another type of its module."
        return MarkdownList.lines(ranked, limit: topTypes, header: header, empty: empty) { type in
            [
                MarkdownTypeName.name(type.identity),
                String(type.ceTotal),
                "\(type.ceConcrete) / \(type.ceProtocol) / \(type.ceView) / \(type.ceNamespace)",
                String(type.caWithinModule)
            ]
        }
    }

    /// The types with the most weighted methods by cognitive complexity,
    /// most first, then in identity order.
    private static func heaviest(_ types: [SyntaxTypeValues]) -> [String] {
        let ranked = top(types.filter { $0.wmcCognitive > 0 }, by: \.wmcCognitive)
        let header = ["Type", "WMC (cognitive)", "WMC (decisions)", "NOM"]
        let empty = "No production type has a member with cognitive complexity."
        return MarkdownList.lines(ranked, limit: topTypes, header: header, empty: empty) { type in
            [
                MarkdownTypeName.name(type.identity),
                String(type.wmcCognitive),
                String(type.wmcDecisions),
                String(type.nom)
            ]
        }
    }

    /// The types with LCOM4 above 1, highest first, then in identity
    /// order, and how many have no LCOM4, by reason.
    private static func uncohesive(_ types: [SyntaxTypeValues]) -> [String] {
        let split = top(types.filter { ($0.lcom4 ?? 0) > 1 }) { $0.lcom4 ?? 0 }
        let header = ["Type", "LCOM4", "NOM", "Stored properties"]
        let empty = "Every type with state is cohesive (LCOM4 ≤ 1)."
        let lines = MarkdownList.lines(split, header: header, empty: empty) { type in
            [MarkdownTypeName.name(type.identity), String(type.lcom4 ?? 0), String(type.nom), String(type.noa)]
        }
        let reasons = CouplingRollup.reasonOrder.map { reason in
            "\(types.count { $0.lcom4 == nil && $0.lcom4NullReason == reason }) \(reason.rawValue)"
        }
        return lines + ["", "LCOM4 not defined: " + reasons.joined(separator: ", ") + "."]
    }

    /// The production types' edges, distinct unresolved and ambiguous
    /// names, and the production targets' unresolved extensions.
    private static func totals(_ syntax: SyntaxCouplingReport, types: [SyntaxTypeValues], scan: ScanReport) -> String {
        let members = Set(types.map(\.identity))
        let edges = syntax.typeEdges.count { members.contains($0.source) && members.contains($0.target) }
        let unresolved = Set(types.flatMap(\.unresolvedTypeRefs)).count
        let ambiguous = Set(types.flatMap(\.ambiguousTypeRefs)).count
        let tests = Set(scan.targets.filter(\.isTest).map(\.name))
        let extensions = syntax.unresolvedExtensions.count { tests.contains($0.module) == false }
        return "Totals over production types: type edges \(edges), unresolved type names (distinct) \(unresolved), "
            + "ambiguous names (distinct) \(ambiguous), unresolved extensions \(extensions)."
    }

    /// `types` by `value`, highest first, then in identity order.
    private static func top(_ types: [SyntaxTypeValues], by value: (SyntaxTypeValues) -> Int) -> [SyntaxTypeValues] {
        types.sorted { lhs, rhs in
            let left = value(lhs)
            let right = value(rhs)
            return left == right ? SyntaxTypeIdentity.precedes(lhs.identity, rhs.identity) : left > right
        }
    }

    /// The note a list cut at `MarkdownList.limit` ends with; nothing when
    /// `count` fits.
    static func capNote(_ count: Int) -> [String] {
        count > MarkdownList.limit ? ["", "(first \(MarkdownList.limit) of \(count); the JSON lists all)"] : []
    }
}
