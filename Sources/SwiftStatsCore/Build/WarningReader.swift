//
//  WarningReader.swift
//  SwiftStatsCore
//
//  Turns the T1 build's warnings into findings (M7, design §6.3). Each
//  `warning` diagnostic becomes a `RawFinding` of tool `swiftc`: its rule
//  the diagnostic ID (`unidentified` when none was printed), its category
//  the group (none for an ungrouped warning), kind `defect`, the message
//  without its bracket suffixes, continuation lines kept, and one place. A
//  warning in a macro expansion takes the place of its `expanded code
//  originates here` note, and is left out when the build also printed it in
//  the code the macro was given (`MacroCopies`). One in code the macro
//  repeats under a `#sourceLocation`, such as a `didSet` in an `@Observable`
//  class, is placed where that code was written (`MacroSources`). Errors,
//  notes and remarks aren't findings.
//  Duplicates (the emit-module job, the dependency scan, the task log's
//  copy, a macro's code repeating one) collapse on (place, ID, message):
//  the compiler can print different warnings with one ID at one place, as
//  for a deprecated type and its deprecated initialiser (issue 124), and
//  each is a finding. Each target that reaches a file through a symbolic
//  link of its own has the warning printed under its own path, so the
//  place's file is compared by its real path; a plugin target's copy has no
//  ID, so it is a finding of its own. Places under the build directory or
//  outside the root are dropped, and counted; a warning with no place in a
//  file (a macro expansion without its origin note, `<unknown>`) or in a
//  file that changed during the scan is unmapped, and counted; a place in a
//  plugin target, which the build compiles without `-debug-diagnostic-names`, is
//  kept and counted apart. A place's path is resolved and looked up among
//  the scanned files' real paths, then the describe's other sources'
//  (`SourcePaths`), so a file reached through a symbolic link or spelled in
//  another case is the scanned file, or the source as the manifest spells
//  it. The existing `FindingMapper` then attaches the places, a file the
//  scan didn't parse `unscanned`. The findings are listed by place, rule
//  and message, strings by their UTF-8 bytes, as the scan orders findings
//  (decided 2026-12-03).
//

import Foundation

/// Reads the build's warnings as `swiftc` findings.
struct WarningReader {
    /// What the warnings gave.
    struct Read: Hashable {
        /// The findings, by file, line, column, rule and message, strings
        /// by their UTF-8 bytes.
        let findings: [RawFinding]
        /// Distinct warnings dropped: under the build directory or outside
        /// the root.
        let dropped: Int
        /// Distinct warnings left unmapped: no place in a file, or in a
        /// file that changed during the scan.
        let unmapped: Int
        /// Distinct warnings in a plugin target, which are findings too.
        let plugin: Int
    }

    /// What two copies of one warning share.
    private struct Copy: Hashable {
        /// The file's path: its real path, or as printed for a place that
        /// is dropped.
        let path: String
        /// Its line.
        let line: Int
        /// Its column.
        let column: Int
        /// The ID; nil when none was printed.
        let identifier: String?
        /// The message.
        let message: String

        /// What the copies of `warning`, at `place` in the file at `path`,
        /// share.
        init(_ warning: BuildDiagnostic, at place: BuildPlace, path: String) {
            self.path = path
            line = place.line
            column = place.column
            identifier = warning.identifier
            message = warning.message
        }
    }

    /// The rule the `warnings:` option records: what changes it changes
    /// the findings.
    static let rule = "warning diagnostics by ID (-debug-diagnostic-names) and group (names of letters, digits "
        + "and dashes between them, joined by ::), continuation lines joined, those its picture repeats, or, when "
        + "none does, read on past a blank line or 20 lines when a later one ends the message with an ID or a "
        + "group directly before its picture, "
        + "deduplicated by place (the file's real path), ID and message, macro expansions at their origin "
        + "note unless the code the macro was given has the warning too, code repeated under #sourceLocation "
        + "where it was written; places outside the package's folder and in the build directory dropped; plugin "
        + "targets counted apart"
    /// The findings' tool.
    static let tool = "swiftc"
    /// The rule of a warning printed without an ID.
    static let unidentified = "unidentified"
    /// The type of a plugin target.
    static let pluginType = "plugin"

    /// The scanned files, then any other sources, by real path.
    private let paths: SourcePaths
    /// The build directory's real path.
    private let build: String
    /// The package's targets, the longest path first.
    private let targets: [TargetSummary]
    /// The scanned files whose bytes changed during the scan.
    private let changed: Set<NFCPath>
    /// The scanned files' paths, by their NFC spelling.
    private let spellings: [NFCPath: String]
    /// The scanned files, parsed, to find the code a macro was given. A
    /// spec, which has no files on disk to measure, sets its own.
    var parsed: [ParsedFile]

    /// A reader for the package with `targets` measured as `measured`,
    /// whose root's real path is `root`, built in the directory whose real
    /// path is `build`; the scanned files `changedFiles` (relative to the
    /// root) changed during the scan.
    init(measured: ScanMeasurements, targets: [TargetSummary], root: String, build: String, changedFiles: Set<String>) {
        self.init(
            measured: measured,
            targets: targets,
            paths: SourcePaths(root: root, files: measured.files),
            build: build,
            changedFiles: changedFiles
        )
    }

    /// A reader for the package with `targets` measured as `measured`,
    /// whose scanned files are `paths`, built in the directory whose real
    /// path is `build`; the scanned files `changedFiles` (relative to the
    /// root) changed during the scan.
    init(
        measured: ScanMeasurements,
        targets: [TargetSummary],
        paths: SourcePaths,
        build: String,
        changedFiles: Set<String>
    ) {
        self.paths = paths
        self.build = build
        self.targets = targets.sorted { ($0.path.count, $0.name) > ($1.path.count, $1.name) }
        changed = Set(changedFiles.map(NFCPath.init))
        spellings = Dictionary(measured.files.map { (NFCPath($0.path), $0.path) }) { first, _ in first }
        parsed = measured.parsed.map(\.file)
    }

    /// Where `diagnostic` is: its file place, or its origin note's for a
    /// macro expansion; nil when it has neither.
    private static func place(of diagnostic: BuildDiagnostic) -> BuildPlace? {
        switch diagnostic.location {
        case .file(let place):
            place

        case .macro:
            diagnostic.origin

        case .unknown:
            nil
        }
    }

    /// `warnings` by the path each is placed at, as printed: of the copies
    /// of one, printed under several links to a file that is no source of
    /// the package's own targets (a local package's), the same one is then
    /// first whichever target was compiled first.
    private static func byPath(_ warnings: [BuildDiagnostic]) -> [BuildDiagnostic] {
        warnings.sorted { PackageScanner.bytesBefore(place(of: $0)?.path ?? "", place(of: $1)?.path ?? "") }
    }

    /// Findings by file, line, column, rule, then message, each string by
    /// its UTF-8 bytes, as `PackageScanner.findingOrder` compares them
    /// (decided 2026-12-03); a missing place reads as an empty file, line
    /// 0 and column 0 there too. Every finding here is of tool `swiftc`,
    /// so this is that order on them as far as the message.
    private static func findingOrder(_ lhs: RawFinding, _ rhs: RawFinding) -> Bool {
        let left = lhs.places.first
        let right = rhs.places.first
        let leftFile = left?.file ?? ""
        let rightFile = right?.file ?? ""
        if leftFile.utf8.elementsEqual(rightFile.utf8) == false {
            return PackageScanner.bytesBefore(leftFile, rightFile)
        }
        let leftPlace = (left?.line ?? 0, left?.column ?? 0)
        let rightPlace = (right?.line ?? 0, right?.column ?? 0)
        if leftPlace != rightPlace {
            return leftPlace < rightPlace
        }
        for (one, other) in [(lhs.rule, rhs.rule), (lhs.message, rhs.message)]
        where one.utf8.elementsEqual(other.utf8) == false {
            return PackageScanner.bytesBefore(one, other)
        }
        return false
    }

    /// The findings and counts of `diagnostics`.
    func read(_ diagnostics: [BuildDiagnostic]) -> Read {
        var seen = Set<Copy>()
        var dropped = Set<Copy>()
        var unmapped = 0
        var plugin = 0
        var findings: [RawFinding] = []
        let printed = diagnostics.filter { $0.severity == .warning }
        let sources = MacroSources(of: printed, files: parsed, path: unchangedPath, read: unscanned)
        let warnings = sources.written(printed)
        let copies = MacroCopies(among: warnings, sources: sources)
        for diagnostic in Self.byPath(warnings) {
            guard let place = Self.place(of: diagnostic) else {
                unmapped += 1
                continue
            }
            guard let relative = relative(place.path) else {
                dropped.insert(Copy(diagnostic, at: place, path: place.path))
                continue
            }
            let nfc = NFCPath(relative)
            let copy = Copy(diagnostic, at: place, path: SourcePaths.resolve(place.path))
            guard copies.contains(diagnostic, in: nfc) == false, seen.insert(copy).inserted else {
                continue
            }
            if changed.contains(nfc) {
                unmapped += 1
                continue
            }
            let path = spellings[nfc] ?? nfc.spelling
            if target(of: path)?.type == Self.pluginType {
                plugin += 1
            }
            findings.append(RawFinding(
                tool: Self.tool,
                rule: diagnostic.identifier ?? Self.unidentified,
                category: diagnostic.group,
                kind: .defect,
                severity: BuildDiagnostic.Severity.warning.rawValue,
                message: diagnostic.message,
                symbol: nil,
                places: [RawFinding.Place(file: path, line: place.line, column: place.column)]
            ))
        }
        return Read(
            findings: findings.sorted(by: Self.findingOrder),
            dropped: dropped.count,
            unmapped: unmapped,
            plugin: plugin
        )
    }

    /// `path` as a path in the package (`SourcePaths`); nil under the
    /// build directory or outside the root.
    private func relative(_ path: String) -> String? {
        guard path.hasPrefix(build + "/") == false else {
            return nil
        }
        return paths.packagePath(of: path, in: nil)
    }

    /// `path` as a path in the package, in NFC; nil also when the file
    /// changed during the scan, so what was parsed may not be what was built.
    private func unchangedPath(_ path: String) -> NFCPath? {
        relative(path).map(NFCPath.init).flatMap { changed.contains($0) ? nil : $0 }
    }

    /// The file at `path` that the scan didn't parse, as one the
    /// configuration excludes: the build compiles it all the same.
    private func unscanned(_ path: NFCPath) -> ParsedFile? {
        let file = URL(fileURLWithPath: paths.root, isDirectory: true).appendingPathComponent(path.spelling)
        return (try? Data(contentsOf: file)).flatMap { SourceDecoding.parsedFile($0, path: path.spelling) }
    }

    /// The target holding the file at `path`: the one listing it, else the
    /// one whose directory holds it, the deepest first.
    private func target(of path: String) -> TargetSummary? {
        targets.first { $0.files.contains(path) }
            ?? targets.first { $0.path.isEmpty || path.hasPrefix($0.path + "/") }
    }
}
