//
//  PackageScanner+Coverage.swift
//  SwiftStatsCore
//
//  The coverage collector's part of a scan (M5). It runs only when the
//  scan asks for it (`scan --coverage`), and starts once the targets are
//  resolved, since it needs only the package's files, so it runs while the
//  package is measured. The tools' skip reason covers a requested run.
//  Once the package is measured, a run that ran is mapped onto its
//  records, the unmapped entries' names demangled by the run's toolchain,
//  and passed through the store's rows (`CoverageRows`), so the scan JSON
//  is what a carried copy would give. A run that failed since llvm-cov
//  couldn't read the coverage data names the files whose line endings are
//  the likely cause.
//

import Foundation

extension PackageScanner {
    /// The warning when the unmapped entries' names couldn't be demangled.
    static let undemangledWarning = ScanWarning(
        file: nil,
        message: "coverage: `swift demangle` failed, so unmapped entries are listed without demangled names"
    )

    /// The warning when the coverage build's index wasn't read, whose
    /// reason the collector's options hold.
    static let unreadIndexWarning = ScanWarning(
        file: nil,
        message: "coverage: the index its build wrote wasn't read (the collector's options say why), so tests are "
            + "linked to public functions by name, which counts too many for overloads"
    )

    /// The warnings mapping coverage can give, which describe the coverage
    /// and so go with it when a rescan carries it (`CoverageCarry`).
    static let coverageMappingWarnings: Set<ScanWarning> = [undemangledWarning, unreadIndexWarning]

    /// What llvm-cov says of coverage data it can't read.
    private static let malformedCoverage = "malformed coverage data"
    /// The most files with old Mac line endings a failure's reason names.
    private static let namedOldFiles = 5

    /// `run`, its reason saying which of `files`, and of the `excluded`
    /// files of the package at `root` (left out of the scan, yet compiled),
    /// have old Mac line endings, when it failed since llvm-cov couldn't
    /// read the coverage data: the Swift compiler doesn't count a carriage
    /// return alone as a new line there, so it can write a region that ends
    /// before it starts, and llvm-cov then refuses the data of every file.
    /// The same run otherwise.
    static func namingOldLineEndings(
        _ run: CoverageRun,
        in files: [ParsedFile],
        excluded: [String],
        root: URL
    ) -> CoverageRun {
        guard run.status.state == .failed, let reason = run.status.reason, reason.contains(malformedCoverage) else {
            return run
        }
        let oldExcluded = excluded.filter { path in
            (try? Data(contentsOf: root.appendingPathComponent(path))).map(hasLoneCarriageReturn) ?? false
        }
        let oldScanned = files.filter { hasLoneCarriageReturn($0.source.utf8) }.map(\.path)
        let old = Set(oldScanned + oldExcluded).sorted(by: NFC.precedes)
        guard old.isEmpty == false else {
            return run
        }
        let more = old.count - namedOldFiles
        let named = old.prefix(namedOldFiles).map(MarkdownCode.span).joined(separator: ", ")
            + (more > 0 ? " and \(more) more" : "")
        return run.with(
            reason: reason + "; the likely cause is the old Mac line endings (a carriage return alone) in \(named), "
                + "which the Swift compiler's coverage data can't describe; change them to line feeds"
        )
    }

    /// Whether `source`'s bytes have a carriage return that no line feed
    /// follows.
    private static func hasLoneCarriageReturn(_ source: some Collection<UInt8>) -> Bool {
        source.split(separator: UInt8(ascii: "\r"), omittingEmptySubsequences: false)
            .dropFirst()
            .contains { $0.first != UInt8(ascii: "\n") }
    }

    /// `run`'s export mapped onto `measured`, the package at `root` with
    /// `targets` and `configuration`, as the store's rows hold it; nil
    /// unless it ran. The warning says when the unmapped entries' names
    /// couldn't be demangled.
    static func coverage(
        of run: CoverageRun,
        measured: ScanMeasurements,
        targets: [TargetSummary],
        configuration: SwiftStatsConfiguration,
        root: URL
    ) -> (report: CoverageReport?, warnings: [ScanWarning]) {
        guard run.status.state == .ran, let export = run.export, let profiles = run.profiles else {
            return (nil, [])
        }
        let mapper = CoverageMapper(
            measured: measured,
            targets: targets,
            root: root,
            excluded: configuration.excluded.map(GlobPattern.init),
            skipPatterns: CoverageArguments.skipPatterns(
                in: configuration.collectors[CoverageAdapter.name]?.arguments ?? []
            ),
            index: profiles.index.snapshot
        )
        var warnings = profiles.index.snapshot == nil ? [Self.unreadIndexWarning] : []
        let report = mapper.report(of: export, profiles: profiles) { names in
            guard names.isEmpty == false, let swift = run.executable else {
                return [:]
            }
            do {
                return try CoverageDemangler.demangled(names, swift: swift, root: root)
            } catch {
                warnings.append(Self.undemangledWarning)
                return [:]
            }
        }
        return (CoverageRows.normalized(report), warnings)
    }

    /// The coverage collector's run on the package at `root`, started in
    /// the background; a skip, already finished, when it wasn't
    /// `requested` or the tools are skipped.
    func startCoverage(
        root: URL,
        configuration: SwiftStatsConfiguration,
        requested: Bool
    ) -> BackgroundJob<CoverageRun> {
        guard requested else {
            return BackgroundJob(finished: .skipped(CoverageAdapter.notRequestedReason))
        }
        if let toolSkipReason {
            return BackgroundJob(finished: .skipped(toolSkipReason))
        }
        return CollectorRun.startCoverage(
            root: root,
            configuration: configuration,
            locator: tools,
            opening: indexSource
        )
    }
}
