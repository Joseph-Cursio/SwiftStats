//
//  SyntaxReduction.swift
//  SwiftStatsCore
//
//  The per-target reduction of a scan's syntax walk (M7b, design §1.3
//  item 4). The walk hands over each target's whole SwiftCodeMetrics
//  analysis before it walks the next, and the reduction keeps only what
//  the scan stores: the target's function records joined, scored and
//  coupled (`SyntaxRecordJoin`), and its types, edges with their credited
//  references, cycles, unresolved extensions and warnings
//  (`SyntaxCouplingBuilder`). The calls lists, type references and raw
//  references are then released with the analysis, so the walk's peak
//  holds one target's. A target's records, type records and files are its
//  own, and so are its types, edges and cycles, so each target is reduced
//  on its own; once the walk ends, the parts are merged into what one
//  join and one build over every target give. A record of no walked
//  target is joined to nothing, and warned about, as one join would.
//

/// Reduces each target's analysis, as the walk hands it over, to what the
/// scan stores.
struct SyntaxReduction {
    /// The function records, keys resolved.
    private let records: [FunctionRecord]
    /// The places of each target's records in `records`, by target name.
    private let placesByModule: [String: [Int]]
    /// Each target's type records, by target name.
    private let typesByModule: [String: [TypeRecord]]
    /// Each target's parsed files, by target name.
    private let filesByModule: [String: [(module: String, file: ParsedFile)]]
    /// File scope, the trees' offsets and the module names.
    private let shared: SyntaxCouplingBuilder.Shared
    /// Each reduced target's function join, in walk order.
    private var functionParts: [SyntaxRecordJoin.Placed] = []
    /// Each reduced target's types, edges and cycles, in walk order.
    private var couplingParts: [SyntaxCouplingBuilder.Part] = []

    /// A reduction of `records` and `collected`'s type records, read from
    /// the `parsed` files, names mapped by `names`.
    init(
        _ records: [FunctionRecord],
        collected: CollectedRecords,
        parsed: [(module: String, file: ParsedFile)],
        names: ModuleNames
    ) {
        self.records = records
        var places: [String: [Int]] = [:]
        for (index, record) in records.enumerated() {
            places[record.module, default: []].append(index)
        }
        placesByModule = places
        typesByModule = Dictionary(grouping: collected.types, by: \.module)
        filesByModule = Dictionary(grouping: parsed, by: \.module)
        shared = SyntaxCouplingBuilder.Shared(
            fileScopedTypes: collected.fileScopedTypes,
            offsets: TreeOffsets(parsed.map(\.file)),
            names: names
        )
    }

    /// Reduces `module`, the next target in walk order, with its whole
    /// analysis.
    mutating func reduce(_ module: ModuleSyntax) {
        let single = PackageSyntax.single(module)
        let places = placesByModule[module.module] ?? []
        let part = SyntaxRecordJoin.part(
            places.map { records[$0] },
            syntax: single,
            files: filesByModule[module.module] ?? []
        )
        functionParts.append(SyntaxRecordJoin.Placed(places: places, module: functionParts.count, part: part))
        couplingParts.append(SyntaxCouplingBuilder.part(
            of: single,
            functions: SyntaxRecordJoin.Joined(records: part.records, matches: part.matches, warnings: []),
            types: typesByModule[module.module] ?? [],
            shared: shared,
            taken: couplingParts.last?.taken ?? [:]
        ))
    }

    /// The records joined and the syntax coupling, once the walk that
    /// gave `syntax` has handed over every target.
    func finish(_ syntax: PackageSyntax) -> (joined: SyntaxRecordJoin.Joined, coupling: SyntaxCouplingBuilder.Built) {
        let reduced = Set(syntax.modules.map(\.module))
        let others = records.indices.filter { reduced.contains(records[$0].module) == false }
        let unwalked = PackageSyntax(modules: [], package: syntax.package, warnings: [])
        let leftOver = SyntaxRecordJoin.part(others.map { records[$0] }, syntax: unwalked, files: [])
        let parts = functionParts + [SyntaxRecordJoin.Placed(places: others, module: nil, part: leftOver)]
        return (
            SyntaxRecordJoin.merged(parts, count: records.count),
            SyntaxCouplingBuilder.merged(couplingParts, syntax: syntax, names: shared.names)
        )
    }
}
