//
//  BuilderJoinModel+Warnings.swift
//  SwiftStatsCoreTests
//
//  The model's warnings, in order. Written from the M7b design, §2.4, §3.6
//  and §3.7, and from how the warnings name a type, given to its author as
//  facts; its author had not read the files under
//  `Sources/SwiftStatsCore/Coupling` or their tests. A second reader
//  corrected an extension's name, from §3.7's table (`BuilderJoinModel`'s
//  header).
//
//  Two of §3.7's cases can't happen on the base: every record that isn't an
//  extension has its type, and every extension record its fact. The number
//  in the dropped-edge warning is written into the words as they stand, so
//  one edge reads `1 SwiftCodeMetrics type edges`.
//

@testable import SwiftStatsCore

extension BuilderJoinModel {
    /// A warning with the line it is ordered by, which isn't stored.
    private struct PlacedWarning {
        /// Its file, or empty for none.
        let file: String
        /// Its line, or 0 for none.
        let line: Int
        /// Its text.
        let message: String
    }

    /// The scan's warnings, sorted by file, line and message.
    var warnings: [ScanWarning] {
        (unjoinedTypes + unjoinedExtensions + disagreements + sharedIdentities + droppedEdgeWarnings)
            .sorted { lhs, rhs in
                if lhs.file == rhs.file, lhs.line != rhs.line {
                    return lhs.line < rhs.line
                }
                return Self.precedes([lhs.file, lhs.message], [rhs.file, rhs.message])
            }
            .map { ScanWarning(file: $0.file.isEmpty ? nil : $0.file, message: $0.message) }
    }

    /// One for each nominal type that no record joins. An unjoined group
    /// has only its extensions' warnings.
    private var unjoinedTypes: [PlacedWarning] {
        let joined = joinedTypes
        return moduleTypes.filter { isGroup($0) == false && joined.contains($0) == false }.map { type in
            PlacedWarning(
                file: type.file ?? "",
                line: 0,
                message: "SwiftCodeMetrics type \(name(type.path)) in \(type.file ?? "an unknown file")"
                    + " joins no type record (inside a macro's arguments?)"
            )
        }
    }

    /// One for each extension whose record was left out, named without the
    /// target. No other record of the base is around it to take it.
    private var unjoinedExtensions: [PlacedWarning] {
        draw.omitted.map { base.records[$0] }.filter(\.isExtension).map { record in
            PlacedWarning(
                file: record.file,
                line: record.line,
                message: "SwiftCodeMetrics extension of \(record.type) at \(record.file):\(record.line)"
                    + " joins no extension record"
            )
        }
    }

    /// One for each joined type that SwiftCodeMetrics keys by its file: no
    /// type of the base is file-scoped to SwiftStats.
    private var disagreements: [PlacedWarning] {
        joinedTypes.filter { $0.file != nil }.compactMap { type in
            primaryRecord(of: type).map { record in
                PlacedWarning(
                    file: record.file,
                    line: record.line,
                    message: "SwiftCodeMetrics and SwiftStats disagree on whether \(type.path) is file-scoped"
                )
            }
        }
    }

    /// One for each joined type that isn't stored, as another has its
    /// identity.
    private var sharedIdentities: [PlacedWarning] {
        let stored = storedTypes
        return joinedTypes.filter { stored.contains($0) == false }.compactMap { second in
            stored.first { identity(of: $0) == identity(of: second) }.map { first in
                PlacedWarning(
                    file: "",
                    line: 0,
                    message: "SwiftCodeMetrics types \(keyedName(first)) and \(keyedName(second))"
                        + " map to one identity; the second isn't stored"
                )
            }
        }
    }

    /// The module's one warning about edges that aren't stored, if any.
    private var droppedEdgeWarnings: [PlacedWarning] {
        let count = droppedEdges
        guard count > 0 else {
            return []
        }
        return [
            PlacedWarning(
                file: "",
                line: 0,
                message: "\(count) SwiftCodeMetrics type edges in \(base.module) name a type that joins"
                    + " no type record; they aren't stored"
            )
        ]
    }

    /// `path` with its target.
    private func name(_ path: String) -> String {
        "\(base.module).\(path)"
    }

    /// The type's name as the identity warning has it, with its file.
    private func keyedName(_ type: ModuleType) -> String {
        name(type.path) + (type.file.map { " @ \($0)" } ?? "")
    }
}
