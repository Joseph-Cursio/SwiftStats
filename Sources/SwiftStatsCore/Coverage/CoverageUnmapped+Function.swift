//
//  CoverageUnmapped+Function.swift
//  SwiftStatsCore
//
//  An export's entry as an unmapped one (M5, PRD §7.8).
//

extension CoverageUnmapped {
    /// The unmapped entry `function` of `path`, for `reason`, not demangled.
    init(_ function: CoverageExportFunction, path: String, reason: String) {
        let first = function.regions.first
        self.init(
            file: path,
            startLine: first?.start.line ?? 0,
            startColumn: first?.start.column ?? 0,
            endLine: first?.end.line ?? 0,
            endColumn: first?.end.column ?? 0,
            count: function.count,
            name: function.name,
            demangled: nil,
            reason: reason
        )
    }
}
