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
//  extensions and module values (`ModuleCouplingMapper`). Types, edges,
//  cycles and extensions never cross a target, so each target is reduced
//  to a part on its own, as the walk hands it over (`SyntaxReduction`;
//  design §1.3 item 4), and the parts are merged; the module values come
//  from the package pass and the imports the walk keeps. Every list is
//  sorted by stated keys, so the block doesn't depend on the order the
//  walk or the collectors gave. Whatever joins nothing is a warning
//  (design §3.7), sorted by file, line and message, an unknown raw value
//  warned once. The file imports SwiftCodeMetrics, so it never spells the
//  four names both modules declare (design §1.5).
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

    /// What every target's part reads alike: file scope, the trees'
    /// offsets and the module names.
    struct Shared: Sendable {
        /// Each file's `private` and `fileprivate` types, as dotted paths,
        /// by path.
        let fileScopedTypes: [String: FileScopedPaths]
        /// The trees' offsets.
        let offsets: TreeOffsets
        /// The package's module names.
        let names: ModuleNames
    }

    /// One target's types, edges, cycles, extensions and warnings, before
    /// they are merged.
    struct Part: Sendable {
        /// Each stored type's values, by identity, cycles not yet set.
        var values: [SyntaxTypeIdentity: SyntaxTypeValues] = [:]
        /// The stored edges.
        var edges: [SyntaxTypeEdge] = []
        /// The cycles with two stored members or more, each in identity
        /// order, not yet numbered.
        var cycles: [[SyntaxTypeIdentity]] = []
        /// The unresolved extensions.
        var unresolvedExtensions: [SyntaxUnresolvedExtension] = []
        /// The warnings of design §3.7.
        var problems: [FunctionCouplingMapper.Problem] = []
        /// Every identity stored so far, this target's included, with the
        /// text naming its type.
        var taken: [SyntaxTypeIdentity: String] = [:]
    }

    /// The syntax coupling of `syntax`, its types joined to `collected`'s
    /// type records and local types through the function join
    /// `functions`, file scope read from `collected`, positions from
    /// `parsedByTarget`, names mapped by `names`: each target reduced on
    /// its own, as a scan reduces it, and the parts merged.
    static func build(
        _ syntax: PackageSyntax,
        _ functions: SyntaxRecordJoin.Joined,
        _ collected: CollectedRecords,
        _ parsedByTarget: [[ParsedFile]],
        names: ModuleNames
    ) -> Built {
        let shared = Shared(
            fileScopedTypes: collected.fileScopedTypes,
            offsets: TreeOffsets(parsedByTarget.flatMap(\.self)),
            names: names
        )
        var parts: [Part] = []
        for (index, module) in syntax.modules.enumerated() {
            let part = part(
                of: .single(module),
                functions: functions.slice(module: index, named: module.module),
                types: collected.types.filter { $0.module == module.module },
                shared: shared,
                taken: parts.last?.taken ?? [:]
            )
            parts.append(part)
        }
        return merged(parts, syntax: syntax, names: names)
    }

    /// The part of `single`, a one-target walk, its types joined to its
    /// target's type records `types` and local types through its function
    /// join `functions`, file scope, positions and names read from
    /// `shared`, none of the identities `taken` holds stored again.
    static func part(
        of single: PackageSyntax,
        functions: SyntaxRecordJoin.Joined,
        types: [TypeRecord],
        shared: Shared,
        taken: [SyntaxTypeIdentity: String]
    ) -> Part {
        let (offsets, names) = (shared.offsets, shared.names)
        let joined = SyntaxTypeJoin.join(single, types: types, functions: functions, offsets: offsets, names: names)
        let context = Context(syntax: single, joined: joined, names: names)
        let identities = SyntaxTypeIdentities(context, fileScopedTypes: shared.fileScopedTypes, taken: taken)
        var part = Part(problems: joined.problems + identities.problems, taken: identities.taken)
        for stored in identities.stored {
            let mapped = typeValues(of: stored, in: context)
            part.values[stored.identity] = mapped.values
            part.problems += mapped.problems
        }
        let kept = identities.keeping(Set(part.values.keys))
        let edges = edges(of: single, identities: kept)
        part.problems += edges.problems
        let credits = TypeReferenceAttribution.credits(context, identities: kept, edges: Set(edges.values.keys))
        part.edges = edgeList(edges.values, credits: credits, offsets: offsets)
        part.cycles = cycles(of: single, identities: kept)
        part.unresolvedExtensions = ModuleCouplingMapper.unresolvedExtensions(of: single, offsets: offsets)
        return part
    }

    /// The block, module values and warnings of `parts`, the module values
    /// and import pairs read from `syntax`, named by `names`.
    static func merged(_ parts: [Part], syntax: PackageSyntax, names: ModuleNames) -> Built {
        var values: [SyntaxTypeIdentity: SyntaxTypeValues] = [:]
        for part in parts {
            values.merge(part.values) { first, _ in first }
        }
        let cycles = numbered(parts.flatMap(\.cycles))
        for cycle in cycles {
            for member in cycle.members {
                values[member]?.cycle = cycle.number
            }
        }
        let moduleEdges = ModuleCouplingMapper.moduleEdges(of: syntax, names: names)
        let report = SyntaxCouplingReport(
            types: values.values.sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) },
            typeEdges: parts.flatMap(\.edges).sorted { lhs, rhs in
                CodePointOrder.precedes(lhs.source.parts + lhs.target.parts, rhs.source.parts + rhs.target.parts)
            },
            typeCycles: cycles,
            moduleEdges: moduleEdges,
            unresolvedExtensions: ModuleCouplingMapper.sorted(parts.flatMap(\.unresolvedExtensions)),
            crossCheck: .notCompared(.indexAbsent)
        )
        return Built(
            report: report,
            moduleValues: ModuleCouplingMapper.moduleValues(of: syntax, names: names, edges: moduleEdges),
            warnings: warnings(of: parts.flatMap(\.problems))
        )
    }

    /// The warnings of `problems`, by file, line and message, each
    /// unknown raw value's once.
    static func warnings(of problems: [FunctionCouplingMapper.Problem]) -> [ScanWarning] {
        var unknowns: Set<String> = []
        let kept = problems.filter { problem in
            problem.message.hasPrefix(unknownPrefix) == false || unknowns.insert(problem.message).inserted
        }
        return kept.sorted(by: FunctionCouplingMapper.Problem.precedes).map { problem in
            ScanWarning(file: problem.file.isEmpty ? nil : problem.file, message: problem.message)
        }
    }

    /// The stored edges, each with the references `credits` gives it and
    /// the line of its first positioned one, read through `offsets`.
    private static func edgeList(
        _ edges: [Pair: EdgeFacts],
        credits: [Pair: TypeReferenceAttribution.Credit],
        offsets: TreeOffsets
    ) -> [SyntaxTypeEdge] {
        edges.map { pair, facts in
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
                conditionalReferences: credit.conditional,
                file: first?.file,
                line: first.flatMap { offsets.line(of: $0.offset, in: $0.file) }
            )
        }
    }
}
