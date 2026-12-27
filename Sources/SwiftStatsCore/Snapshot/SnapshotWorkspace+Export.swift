//
//  SnapshotWorkspace+Export.swift
//  SwiftStatsCore
//
//  A scan of a past commit from an export (PRD §7.13, §10), shared by
//  `diff` and `backfill`. An old `.swift-version` can pin a toolchain that
//  is no longer installed or can't describe the manifest, whether it is
//  the package's own or, for a nested package, the one the export inherits
//  from above it; the export is scratch, so a failed scan is tried once
//  more without either pin. A file macOS refuses for its name is left out
//  of the export, and a warning in the snapshot says so, or the error when
//  the scan fails.
//

import Foundation

extension SnapshotWorkspace {
    /// Exports `commit` of the package where `git` places it and scans it
    /// with `exportScanner`, reading history from `history`; the note says
    /// which files the export left out (`RefusedNames`) and when the scan
    /// needed the export's toolchain pins removed. An error says which files
    /// were left out too.
    func scanExport(
        _ commit: String,
        git: GitState,
        scanner exportScanner: SnapshotScanner,
        history: HistorySource
    ) throws -> (snapshot: ScannedSnapshot, note: String?) {
        let export = try RevisionExport.export(commit: commit, packagePath: git.packagePath, from: root)
        let exported = export.package
        defer { ScratchRegistry.shared.remove(RevisionExport.workDirectory(of: exported)) }
        let state = GitState(commit: commit, branch: nil, isDirty: false, dirtyHash: nil, packagePath: git.packagePath)
        let scan = {
            let scanned = try exportScanner.scan(
                packageAt: exported,
                configurationFile: self.configurationFile ?? StoreLocation.localConfiguration(packageRoot: exported),
                git: state,
                history: history
            )
            return ScannedSnapshot(
                info: scanned.info,
                report: scanned.report.with(warnings: [export.refused.warning].compactMap(\.self))
            )
        }
        do {
            return (try scan(), export.refused.note)
        } catch {
            let pins = RevisionExport.toolchainPins(of: exported)
            guard pins.isEmpty == false else {
                throw export.refused.explaining(error)
            }
            for pin in pins {
                try FileManager.default.removeItem(at: pin)
            }
            let notes = [export.refused.note, "scanned without its .swift-version toolchain pin"]
            do {
                return (try scan(), notes.compactMap(\.self).joined(separator: "; "))
            } catch {
                throw export.refused.explaining(error)
            }
        }
    }
}
