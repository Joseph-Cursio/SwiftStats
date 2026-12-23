//
//  CoverageFileRegions.swift
//  SwiftStatsCore
//
//  A file's code regions with the entries they come from, to tell how often
//  the code at a position ran (PRD §7.8, issue 65). The export's segments
//  don't: they merge regions with one range, such as a stored property's
//  initial value and the closure that is all of it, into the larger count.
//

/// The code regions of one file.
struct CoverageFileRegions {
    /// A region and the mangled name of its entry.
    struct Entry: Hashable, Sendable {
        /// The entry's mangled name.
        let name: String
        /// The region.
        let region: CoverageRegion
    }

    /// The regions.
    private let entries: [Entry]

    /// The regions `entries`.
    init(_ entries: [Entry]) {
        self.entries = entries
    }

    /// The code regions of `functions`, by the name of the file they are in.
    static func byFile(_ functions: [CoverageExportFunction]) -> [String: Self] {
        var found: [String: [Entry]] = [:]
        for function in functions {
            let files = function.filenames
            for region in function.regions where region.isCode && files.indices.contains(region.fileID) {
                found[files[region.fileID], default: []].append(Entry(name: function.name, region: region))
            }
        }
        return found.mapValues(Self.init)
    }

    /// Whether `lhs` holds no more than `rhs`, both holding one position:
    /// regions nest, so it starts later, or there and ends no later.
    private static func isInner(_ lhs: CoverageRegion, than rhs: CoverageRegion) -> Bool {
        lhs.start != rhs.start ? lhs.start > rhs.start : lhs.end <= rhs.end
    }

    /// Whether the compiler miscounts a statement on `path`: it says it ran
    /// more or less often than the block holding it began.
    func isMiscounted(_ path: BlockPath) -> Bool {
        path.levels.contains { count(at: $0.block) != count(at: $0.statement) }
    }

    /// How often the code at `position` ran: the count of the innermost
    /// region holding it; nil when none does. Of entries with that very
    /// range, one declared inside another, whose mangled name goes on from
    /// the other's, says; else the largest count does.
    func count(at position: SourcePosition) -> Int64? {
        let holding = entries.filter { $0.region.start <= position && position < $0.region.end }
        guard var inner = holding.first?.region else {
            return nil
        }
        for entry in holding where Self.isInner(entry.region, than: inner) {
            inner = entry.region
        }
        let sharing = holding.filter { $0.region.start == inner.start && $0.region.end == inner.end }
        return sharing
            .filter { entry in
                sharing.contains { $0.name != entry.name && $0.name.hasPrefix(entry.name) } == false
            }
            .map(\.region.executionCount)
            .max()
    }
}
