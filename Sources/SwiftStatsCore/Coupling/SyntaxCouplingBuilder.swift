//
//  SyntaxCouplingBuilder.swift
//  SwiftStatsCore
//
//  Builds the scan's `syntaxCoupling` and the module values (M7b, design
//  §2.3–§2.5, §3): SwiftCodeMetrics' types joined to the type records
//  (`SyntaxTypeJoin`), each joined type under its identity with its
//  values, the edges whose two endpoints joined, each credited with its
//  type references (`TypeReferenceAttribution`), the cycles over the
//  stored types, numbered, and each target's imports, unresolved
//  extensions and module values (`ModuleCouplingMapper`). Every list is
//  sorted by stated keys, so the block doesn't depend on the order the
//  walk or the collectors gave. Whatever joins nothing is a warning
//  (design §3.7), sorted by file, line and message. The file imports
//  SwiftCodeMetrics, so it never spells the four names both modules
//  declare (design §1.5).
//

import SwiftCodeMetrics

/// Builds the syntax side's types, edges, cycles and module values.
enum SyntaxCouplingBuilder {
    /// The block, the module values and the warnings.
    struct Built: Sendable {
        /// The scan JSON's `syntaxCoupling`.
        let report: SyntaxCouplingReport
        /// Each target's module values, by target name.
        let moduleValues: [String: SyntaxModuleValues]
        /// The warnings of design §3.7, by file, line and message.
        let warnings: [ScanWarning]
    }

    /// What the builder reads: the walk, the type join and the names.
    struct Context {
        /// The walk.
        let syntax: PackageSyntax
        /// The type join.
        let joined: SyntaxTypeJoin.Joined
        /// The module names.
        let names: ModuleNames

        /// The type records with their tree bytes.
        var placed: SyntaxTypeJoin.PlacedRecords {
            joined.placed
        }

        /// The trees' offsets.
        var offsets: TreeOffsets {
            joined.placed.offsets
        }
    }

    /// Two syntax types, an edge's source and target.
    struct Pair: Hashable, Sendable {
        /// The source.
        let source: SyntaxTypeIdentity
        /// The target.
        let target: SyntaxTypeIdentity
    }

    /// The syntax coupling of `syntax`, its types joined to `collected`'s
    /// type records and local types through the function join
    /// `functions`, file scope read from `collected`, positions from
    /// `parsedByTarget`, names mapped by `names`.
    static func build(
        _ syntax: PackageSyntax,
        _ functions: SyntaxRecordJoin.Joined,
        _ collected: CollectedRecords,
        _ parsedByTarget: [[ParsedFile]],
        names: ModuleNames
    ) -> Built {
        let offsets = TreeOffsets(parsedByTarget.flatMap(\.self))
        let types = collected.types
        let joined = SyntaxTypeJoin.join(syntax, types: types, functions: functions, offsets: offsets, names: names)
        let context = Context(syntax: syntax, joined: joined, names: names)
        let identities = SyntaxTypeIdentities(context, fileScopedTypes: collected.fileScopedTypes)
        var problems = context.joined.problems + identities.problems
        var values: [SyntaxTypeIdentity: SyntaxTypeValues] = [:]
        for stored in identities.stored {
            let mapped = typeValues(of: stored, in: context)
            values[stored.identity] = mapped.values
            problems += mapped.problems
        }
        let kept = identities.keeping(Set(values.keys))
        let edges = edges(of: syntax, identities: kept)
        problems += edges.problems
        let credits = TypeReferenceAttribution.credits(context, identities: kept, edges: Set(edges.values.keys))
        let cycles = cycles(of: syntax, identities: kept)
        for cycle in cycles {
            for member in cycle.members {
                values[member]?.cycle = cycle.number
            }
        }
        let moduleEdges = ModuleCouplingMapper.moduleEdges(of: syntax, names: names)
        let report = SyntaxCouplingReport(
            types: values.values.sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) },
            typeEdges: edgeList(edges.values, credits: credits, offsets: offsets),
            typeCycles: cycles,
            moduleEdges: moduleEdges,
            unresolvedExtensions: ModuleCouplingMapper.unresolvedExtensions(of: syntax, offsets: offsets),
            crossCheck: .notBuilt
        )
        let warnings = problems.sorted(by: FunctionCouplingMapper.Problem.precedes).map { problem in
            ScanWarning(file: problem.file.isEmpty ? nil : problem.file, message: problem.message)
        }
        return Built(
            report: report,
            moduleValues: ModuleCouplingMapper.moduleValues(of: syntax, names: names, edges: moduleEdges),
            warnings: warnings
        )
    }

    /// The stored edges, by source, then target, in identity order, each
    /// with the references `credits` gives it and the line of its first
    /// positioned one, read through `offsets`.
    private static func edgeList(
        _ edges: [Pair: EdgeFacts],
        credits: [Pair: TypeReferenceAttribution.Credit],
        offsets: TreeOffsets
    ) -> [SyntaxTypeEdge] {
        let ordered = edges.keys.sorted { lhs, rhs in
            CodePointOrder.precedes(lhs.source.parts + lhs.target.parts, rhs.source.parts + rhs.target.parts)
        }
        return ordered.compactMap { pair in
            guard let facts = edges[pair] else {
                return nil
            }
            let credit = credits[pair] ?? TypeReferenceAttribution.Credit()
            let first = credit.first
            return SyntaxTypeEdge(
                source: pair.source,
                target: pair.target,
                kinds: facts.kinds,
                targetClass: facts.targetClass,
                weakOrUnowned: facts.weakOrUnowned,
                references: credit.references,
                aliasOnly: credit.references > 0 && credit.aliases == credit.references,
                file: first?.file,
                line: first.flatMap { offsets.line(of: $0.offset, in: $0.file) }
            )
        }
    }
}
