//
//  CoverageAttachments.swift
//  SwiftStatsCore
//
//  Gathers the coverage outside every record (M5, PRD §6.1): the code
//  regions of the entries attached to a type or a file, and then the
//  mapped lines of each kept file that no record spans, each credited to
//  the innermost type holding it, else to its file. Every mapped line
//  of a file then lies in some record's span or in exactly one
//  attachment. Records' line tallies don't sum to the file's lines: by
//  llvm-cov's per-function rule a line shared by one-line sibling
//  accessors, or by a record and a nested one on the same line, counts
//  once for each of them.
//

/// Coverage attached to types and files.
struct CoverageAttachments {
    /// What an attachment is keyed by.
    private struct Key: Hashable {
        /// `type` or `file`.
        let attachedTo: FindingTarget
        /// The type's owner text or the file's path.
        let owner: String
    }

    /// What the mangled name of a getter ends with. Of what is attached,
    /// only lazy properties have one: a computed property's is a record.
    private static let getterSuffix = "vg"

    /// The generated files.
    private let generated: Set<String>
    /// Each parsed file with its module, by path.
    private let parsed: [String: (module: String, file: ParsedFile)]
    /// How often the package's code ran, by where it starts.
    private let counts: EntryCounts
    /// Where the closures types keep start, in each file asked for.
    private var closures: [String: Set<SourcePosition>] = [:]
    /// The package's initialisers, once asked for.
    private var callers: ClosureCallers?
    /// The attached regions by key, then by file.
    private var regions: [Key: [String: [CoverageRegion]]] = [:]
    /// Those that using an instance runs (`isOnUse`), by key, then by file.
    private var useRegions: [Key: [String: [CoverageRegion]]] = [:]

    /// Nothing attached yet, in a scan of the files `parsed`, by path, with
    /// their modules, whose `generated` files are these and whose code ran as
    /// often as `counts` says.
    init(generated: Set<String>, parsed: [String: (module: String, file: ParsedFile)], counts: EntryCounts) {
        self.generated = generated
        self.parsed = parsed
        self.counts = counts
    }

    /// The tally of `regions`, by file, each range of a file once.
    private static func tally(_ regions: [String: [CoverageRegion]]) -> CoverageTally {
        CoverageRecordLines.tally(of: regions.values.flatMap(CoverageRecordLines.deduplicated))
    }

    /// Whether using an instance of a type runs `function`, attached to it,
    /// rather than building one: a lazy property's getter, or a closure in
    /// an initial value that building one doesn't call, as one the type
    /// keeps (`isKept`), or didn't.
    private static func isOnUse(_ function: CoverageExportFunction, isKept: Bool) -> Bool {
        function.name.hasSuffix(getterSuffix)
            || ((function.count < 1 || isKept) && function.name.contains(/fU\d*_$/))
    }

    /// Attaches `attached`, code regions of `file` from the entry
    /// `function`, to what `target` and `owner` name; none attaches nothing.
    mutating func attach(
        _ attached: [CoverageRegion],
        of function: CoverageExportFunction,
        in file: String,
        to target: FindingTarget,
        owner: String
    ) {
        guard let start = attached.first?.start else {
            return
        }
        let key = Key(attachedTo: target, owner: owner)
        regions[key, default: [:]][file, default: []] += attached
        if target == .type, Self.isOnUse(function, isKept: isKept(start, in: file)) {
            useRegions[key, default: [:]][file, default: []] += attached
        }
    }

    /// Whether a closure a type keeps starts at `start` in `file`.
    private mutating func isKept(_ start: SourcePosition, in file: String) -> Bool {
        if let known = closures[file] {
            return known.contains(start)
        }
        let starts = parsed[file].map { source in
            StoredClosures.starts(in: source.file, module: source.module, callers: closureCallers())
        } ?? []
        closures[file] = starts
        return starts.contains(start)
    }

    /// The package's initialisers, which may call or keep a closure.
    private mutating func closureCallers() -> ClosureCallers {
        if let callers {
            return callers
        }
        let found = ClosureCallers(files: parsed.keys.sorted().compactMap { parsed[$0] }, counts: counts)
        callers = found
        return found
    }

    /// The attachments, with the lines of the `kept` files (`fileLines`)
    /// that no record of `placement` spans; by what they attach to, then
    /// owner (`CoverageAttachment.order`).
    func attachments(
        fileLines: [String: [CoverageLineIterator.Line]],
        kept: [String],
        placement: PositionPlacement
    ) -> [CoverageAttachment] {
        var lines: [Key: [CoverageLineIterator.Line]] = [:]
        var files = regions.mapValues { Set($0.keys) }
        for path in kept {
            let spanned = placement.records(in: path).reduce(into: Set<Int>()) { spans, record in
                spans.formUnion(placement.span(of: record))
            }
            for line in fileLines[path] ?? [] where spanned.contains(line.line) == false {
                let owner = placement.typeOwner(holding: line.line, in: path)
                let key = owner.map { Key(attachedTo: .type, owner: $0) } ?? Key(attachedTo: .file, owner: path)
                lines[key, default: []].append(line)
                files[key, default: []].insert(path)
            }
        }
        return Set(regions.keys).union(lines.keys)
            .map { key in
                CoverageAttachment(
                    owner: key.owner,
                    attachedTo: key.attachedTo,
                    lines: CoverageRecordLines.tally(of: lines[key] ?? []),
                    regions: Self.tally(regions[key] ?? [:]),
                    onUse: Self.tally(useRegions[key] ?? [:]),
                    generated: (files[key] ?? []).isSubset(of: generated)
                )
            }
            .sorted(by: CoverageAttachment.order)
    }
}
