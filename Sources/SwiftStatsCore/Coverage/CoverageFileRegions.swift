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
    /// more or less often than the block holding it began or, when something
    /// left the block before it, than the code after the last that did.
    func isMiscounted(_ path: BlockPath) -> Bool {
        path.levels.contains(where: isMiscounted)
    }

    /// Whether the compiler miscounts the statement of `level` (see
    /// `isMiscounted(_:)` for a path), or one before it that something left
    /// the block from: the code after that ran less often by no more than
    /// what can leave did.
    private func isMiscounted(_ level: BlockPath.Level) -> Bool {
        guard var expected = count(at: level.block) else {
            return false
        }
        for exit in level.exits where exit.places.contains(where: ran) {
            let next = count(at: exit.next) ?? 0
            let least = exit.places.reduce(expected) { $0 - min($0, count(at: $1) ?? 0) }
            if next < least {
                return true
            }
            expected = next
        }
        return expected != count(at: level.statement)
    }

    /// Whether the compiler counts too few in what follows a `repeat` on
    /// `path`: a `break` or `continue` of it ran.
    func isShort(_ path: BlockPath) -> Bool {
        path.repeating.contains(where: ran)
    }

    /// Whether a call can have thrown instead of what `cause` is for: a
    /// region starts where one ends, or one around the `try` ends there,
    /// which leaves no code for another. An operator can have too, if a
    /// region starts where the code under the `try` ends.
    func showsThrow(insteadOf cause: UncountedErrors.Cause) -> Bool {
        entries.contains { entry in
            cause.calls.contains(entry.region.start) || entry.region.start == cause.end
                || (entry.region.start <= cause.start && cause.calls.contains(entry.region.end))
        }
    }

    /// Whether the code at `position` ran.
    private func ran(at position: SourcePosition) -> Bool {
        count(at: position).map { $0 > 0 } == true
    }

    /// How often the code at `position` ran, by any region.
    func count(at position: SourcePosition) -> Int64? {
        count(at: position, inside: nil)
    }

    /// How often the code at `position` ran: the count of the innermost
    /// region holding it, of those that don't start before `outermost` when
    /// it is given; nil when none does. Of entries with that very range, one
    /// declared inside another, whose mangled name goes on from the other's,
    /// says; else the largest count does.
    func count(at position: SourcePosition, inside outermost: SourcePosition?) -> Int64? {
        let holding = entries.filter { entry in
            entry.region.start <= position && position < entry.region.end
                && outermost.map { $0 <= entry.region.start } != false
        }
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
