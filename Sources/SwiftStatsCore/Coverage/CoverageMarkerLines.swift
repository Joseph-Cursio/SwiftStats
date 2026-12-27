//
//  CoverageMarkerLines.swift
//  SwiftStatsCore
//
//  What coverage says of a kept file's crash markers, on the lines whose own
//  count doesn't say it (PRD §7.8, issue 65). The compiler gives each side
//  of `?:`, the right side of `??`, `&&` and `||`, each closure and the code
//  after an early exit a region of its own, so a marker ran when the
//  innermost region holding its `!` did. Where the region says less
//  (`MarkerBasis`), a marker in one that ran is unsure, and so is one the
//  compiler miscounts in a result builder, after a `repeat`, or in what a
//  loop tests on each turn or a `catch` tests (`BlockPath`). In a part of
//  an expression with a counter of its own, what comes before that part
//  doesn't matter (`OwnCounter`). A marker in no region, such as one in a
//  default argument, has no count (`CrashMarkerPositions.Marker.value`).
//

/// Finds what the lines' own counts don't say of crash markers.
enum CoverageMarkerLines {
    /// What groups markers: the line and rule SwiftProjectLint reports.
    private struct Key: Hashable {
        /// The rule.
        let rule: String
        /// The line.
        let line: Int
    }

    /// What coverage says of one marker.
    private enum Outcome: Hashable {
        /// It ran.
        case ran
        /// No region holds it.
        case uncounted
        /// It didn't run.
        case unrun
        /// It may have run.
        case unsure
    }

    /// The marker lines of the file `source` with the code `regions` and the
    /// mapped `lines`, in a package where the getters of the properties
    /// `getters` can throw; none when it wasn't parsed or has no region.
    static func lines(
        in source: (module: String, file: ParsedFile)?,
        regions: CoverageFileRegions?,
        lines mapped: [CoverageLineIterator.Line],
        getters: ThrowingGetters.Names
    ) -> [CoverageMarkerLine] {
        guard let source, let regions else {
            return []
        }
        return lines(
            of: CrashMarkerPositions.markers(of: source.file, module: source.module, getters: getters),
            regions: regions,
            lines: mapped
        )
    }

    /// The marker lines of a file with the crash markers `markers`, the
    /// code `regions` and the mapped `lines`, by line, then rule. A line whose
    /// count says it all is left out: one that ran whole with markers that
    /// ran, or one that didn't with markers that didn't.
    static func lines(
        of markers: [CrashMarkerPositions.Marker],
        regions: CoverageFileRegions,
        lines: [CoverageLineIterator.Line]
    ) -> [CoverageMarkerLine] {
        guard markers.isEmpty == false else {
            return []
        }
        let mapped = Dictionary(lines.map { ($0.line, $0) }) { first, _ in first }
        return Dictionary(grouping: markers) { Key(rule: $0.rule, line: $0.line) }
            .compactMap { key, sharing -> CoverageMarkerLine? in
                guard let line = mapped[key.line] else {
                    return nil
                }
                let outcomes = sharing.map { outcome(of: $0, regions: regions) }
                let implied: Outcome = line.ran ? .ran : .unrun
                guard line.partlyRun || outcomes.contains(where: { $0 != implied }) else {
                    return nil
                }
                let counts = Dictionary(outcomes.map { ($0, 1) }, uniquingKeysWith: +)
                return CoverageMarkerLine(
                    line: key.line,
                    rule: key.rule,
                    unrun: counts[.unrun] ?? 0,
                    uncounted: counts[.uncounted] ?? 0,
                    unsure: counts[.unsure] ?? 0,
                    total: outcomes.count
                )
            }
            .sorted { ($0.line, $0.rule) < ($1.line, $1.rule) }
    }

    /// What `regions` say of `marker`.
    private static func outcome(of marker: CrashMarkerPositions.Marker, regions: CoverageFileRegions) -> Outcome {
        if let own = marker.own.first(where: { regions.hasRegion(from: $0.start, holding: marker.position) }) {
            guard let count = regions.count(at: marker.position), CoverageCount.isSaturated(count) == false else {
                return .unsure
            }
            return count > 0 ? outcome(of: marker, on: own.basis, regions: regions) : .unrun
        }
        let deciding = if case .label(let start) = marker.basis { start } else { marker.position }
        guard let count = regions.count(at: deciding, inside: marker.value) else {
            // The compiler leaves out a closure that nothing reaches. The
            // others can run all the same: code above can use a local
            // function or type.
            return marker.isInClosure && regions.count(at: deciding) == 0 ? .unrun : .uncounted
        }
        // One worked out as below 0 reads as saturated, and nothing runs so
        // often: it says neither that the marker ran nor that it didn't.
        guard CoverageCount.isSaturated(count) == false else {
            return .unsure
        }
        let isRun = count > 0
        // Code beside the wrong count, and not in a side worked out from
        // it or after something left, still ran when its count says so.
        if marker.path.isOtherSide || isRun == false || regions.isRest(count, on: marker.path),
           regions.isMiscounted(marker.path) {
            return .unsure
        }
        // One counted too low ran if its count is above 0.
        if isRun == false, regions.isShort(marker.path) || marker.path.testedBy.map(regions.ran) == true {
            return .unsure
        }
        return isRun ? outcome(of: marker, on: marker.basis, regions: regions) : .unrun
    }

    /// What `regions` say of `marker` on `basis`, whose region ran.
    private static func outcome(
        of marker: CrashMarkerPositions.Marker,
        on basis: MarkerBasis,
        regions: CoverageFileRegions
    ) -> Outcome {
        switch basis {
        case .afterReads(let causes):
            causes.allSatisfy { regions.rulesOut($0, at: marker.position) } ? .ran : .unsure

        case .label, .part:
            .unsure

        case .region:
            .ran
        }
    }
}
