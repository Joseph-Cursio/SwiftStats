//
//  CoverageFileRegions.swift
//  SwiftStatsCore
//
//  A file's code regions with the entries they come from, to tell how often
//  the code at a position ran (PRD §7.8, issue 65). The export's segments
//  don't: they merge regions with one range, such as a stored property's
//  initial value and the closure that is all of it, into the larger count.
//

/// The code regions of one file, and those of the code left out of the build.
struct CoverageFileRegions {
    /// A region and the mangled name of its entry.
    struct Entry: Hashable, Sendable {
        /// The entry's mangled name.
        let name: String
        /// The region.
        let region: CoverageRegion
    }

    /// The code regions.
    private let entries: [Entry]
    /// The skipped regions: the code of inactive `#if`s.
    private let skipped: [CoverageRegion]

    /// The regions `entries`, code and skipped ones.
    init(_ entries: [Entry]) {
        self.entries = entries.filter(\.region.isCode)
        skipped = entries.map(\.region).filter(\.isSkipped)
    }

    /// The code and skipped regions of `functions`, by the name of the file
    /// they are in.
    static func byFile(_ functions: [CoverageExportFunction]) -> [String: Self] {
        var found: [String: [Entry]] = [:]
        for function in functions {
            let files = function.filenames
            for region in function.regions
            where (region.isCode || region.isSkipped) && files.indices.contains(region.fileID) {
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
    /// left the block before it, than the code after the last that did. Only
    /// a result builder's code is counted so.
    func isMiscounted(_ path: BlockPath) -> Bool {
        path.isInBuilder && path.levels.contains(where: isMiscounted)
    }

    /// Whether the compiler miscounts the statement of `level` (see
    /// `isMiscounted(_:)` for a path), or one before it that something left
    /// the block from: the code after that ran less often, by no more than
    /// what can leave did and no less than what is known to have. After a
    /// `do` with a `catch` it may count more than ran, an error no call
    /// threw being counted twice (`UncountedErrors`); no more can have run
    /// than before it.
    private func isMiscounted(_ level: BlockPath.Level) -> Bool {
        guard var expected = count(at: level.block) else {
            return false
        }
        var most = expected
        for exit in level.exits where exit.places.contains(where: { ran(at: $0.start) }) {
            let next = count(at: exit.next) ?? 0
            let left = exit.places.map(leaving)
            let least = left.reduce(most) { $0 - min($0, $1.upperBound) }
            let greatest = left.reduce(most) { $0 - min($0, $1.lowerBound) }
            if next < least || (exit.isCatching == false && next > greatest) {
                return true
            }
            expected = next
            most = exit.isCatching ? min(most, next) : next
        }
        return expected != count(at: level.statement)
    }

    /// Whether `count`, a marker's on `path`, is what something that left
    /// took off the count of a block around it: a call that threw before it
    /// in its statement, or anything in the statements before that.
    func isRest(_ count: Int64, on path: BlockPath) -> Bool {
        path.levels.first.map { self.count(at: $0.statement) != count } == true || path.levels.contains { level in
            level.exits.contains { exit in exit.places.contains { leaving(by: $0).upperBound > 0 } }
        }
    }

    /// How often `place` left as the compiler counts it. What threw under a
    /// `try` it takes off where a region starts after it, by the `try`'s
    /// end; where the code ends with the `try` that can't be seen.
    private func leaving(by place: BlockPath.Place) -> ClosedRange<Int64> {
        guard isSkipped(place.start) == false, let before = innermost(at: place.start, inside: nil),
              let count = count(at: place.start) else {
            return 0...0
        }
        guard case .onError(_, let end) = place else {
            return count...count
        }
        guard let end, let after = innermost(at: end, inside: nil), before.start <= after.start,
              let rest = self.count(at: end) else {
            return 0...count
        }
        let thrown = max(count - rest, 0)
        return thrown...thrown
    }

    /// Whether the compiler counts too few in what follows a `repeat` on
    /// `path`: a `break` or `continue` of it ran.
    func isShort(_ path: BlockPath) -> Bool {
        path.repeating.contains(where: ran)
    }

    /// Whether the regions show that `cause` can't have skipped the code at
    /// `position`.
    func rulesOut(_ cause: UncountedErrors.Cause, at position: SourcePosition) -> Bool {
        switch cause {
        case .certain:
            false

        case let .caught(error, start):
            innermost(at: position, inside: nil).map { $0.start <= start } == true || rulesOut(error, at: position)

        case .getter(let ends):
            ends.contains(where: hasRegion)

        case let .read(start, calls, end):
            // A region starts where a call that can throw ends, or one
            // around the `try` ends there, which leaves no code for another.
            // An operator can have thrown too, if a region starts where the
            // code under the `try` ends.
            (calls + [end]).contains(where: hasRegion(from:)) || entries.contains { entry in
                entry.region.start <= start && calls.contains(entry.region.end)
            }

        case let .through(error, places):
            places.allSatisfy { isSkipped($0) || (hasRegion(from: $0) && ran(at: $0) == false) }
                || rulesOut(error, at: position)
        }
    }

    /// Whether a region starts at `start`.
    private func hasRegion(from start: SourcePosition) -> Bool {
        entries.contains { $0.region.start == start }
    }

    /// Whether a region that starts at `start` holds `position`.
    func hasRegion(from start: SourcePosition, holding position: SourcePosition) -> Bool {
        entries.contains { $0.region.start == start && position < $0.region.end }
    }

    /// Whether the code at `position` ran, which no code of an inactive
    /// `#if` does, though the region around that holds it.
    func ran(at position: SourcePosition) -> Bool {
        isSkipped(position) == false && count(at: position).map { $0 > 0 } == true
    }

    /// Whether `position` is in the code of an inactive `#if`.
    private func isSkipped(_ position: SourcePosition) -> Bool {
        skipped.contains { $0.start <= position && position < $0.end }
    }

    /// The innermost region holding `position`, of those that don't start
    /// before `outermost` when it is given; nil when none does.
    private func innermost(at position: SourcePosition, inside outermost: SourcePosition?) -> CoverageRegion? {
        var inner: CoverageRegion?
        for region in entries.lazy.map(\.region) where region.start <= position && position < region.end
            && outermost.map({ $0 <= region.start }) != false {
            inner = inner.map { Self.isInner(region, than: $0) ? region : $0 } ?? region
        }
        return inner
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
        guard let inner = innermost(at: position, inside: outermost) else {
            return nil
        }
        let sharing = entries.filter { $0.region.start == inner.start && $0.region.end == inner.end }
        return sharing
            .filter { entry in
                sharing.contains { $0.name != entry.name && $0.name.hasPrefix(entry.name) } == false
            }
            .map(\.region.executionCount)
            .max()
    }
}
