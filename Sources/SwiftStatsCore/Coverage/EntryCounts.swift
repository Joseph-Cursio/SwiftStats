//
//  EntryCounts.swift
//  SwiftStatsCore
//
//  How often the code starting at each place ran, from the coverage
//  export's entries, for `ClosureCallers`. The compiler gives every body it
//  compiles an entry, one nothing uses too, so code in an `#if` without one,
//  in a module with others, wasn't compiled.
//

/// The entry counts of the package's code.
struct EntryCounts {
    /// Each file's, by where the entry's code starts.
    private var counts: [String: [SourcePosition: Int64]] = [:]
    /// The targets with an entry.
    private var targets: Set<String> = []

    /// None known.
    init() {
        // Nothing to add.
    }

    /// Those of `functions`, whose files are sorted into `classes`.
    init(_ functions: [CoverageExportFunction], in classes: [String: PackageFileClass]) {
        for function in functions {
            guard case let .kept(path, module)? = function.filenames.first.flatMap({ classes[$0] }),
                  let start = function.regions.first(where: \.isCode)?.start else {
                continue
            }
            targets.insert(module)
            counts[path, default: [:]][start] = max(counts[path]?[start] ?? 0, function.count)
        }
    }

    /// Whether the target `target` has an entry.
    func hasEntries(for target: String) -> Bool {
        targets.contains(target)
    }

    /// How often the code starting at `start` in the file at `path` ran;
    /// nil when no entry says.
    func count(at start: SourcePosition, in path: String) -> Int64? {
        counts[path]?[start]
    }
}
