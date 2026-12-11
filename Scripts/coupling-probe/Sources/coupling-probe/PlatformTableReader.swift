//
//  PlatformTableReader.swift
//  coupling-probe
//
//  The probe decodes SwiftCodeMetrics' platform table itself and passes it
//  explicitly, so the library's `Bundle.module` accessor is never used.
//  Without `--table`, it reads the resource bundle beside its own binary,
//  in the Swift Build layout and then the flat one, and stops when neither
//  decodes: a probe without the table would count platform names as
//  external and compare with nothing.
//

import Foundation
import SwiftCodeMetrics

/// Finds and decodes `PlatformTable.json`.
enum PlatformTableReader {
    /// The resource bundle's directory name.
    static let bundleName = "SwiftCodeMetrics_SwiftCodeMetrics.bundle"
    /// The table's place inside the bundle, Swift Build layout first.
    static let layouts = ["Contents/Resources/PlatformTable.json", "PlatformTable.json"]

    /// The table at `path`, or beside the running binary when `path` is nil,
    /// with the file it came from.
    static func read(path: String?) throws -> (table: PlatformTable, file: String) {
        let candidates: [URL]
        if let path {
            candidates = [URL(fileURLWithPath: path)]
        } else {
            let binary = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
            let directory = binary.deletingLastPathComponent().appendingPathComponent(bundleName)
            candidates = layouts.map { directory.appendingPathComponent($0) }
        }
        for candidate in candidates {
            guard let data = try? Data(contentsOf: candidate),
                  let table = try? JSONDecoder().decode(PlatformTable.self, from: data) else {
                continue
            }
            return (table, candidate.path)
        }
        throw ProbeFailure(message: "no platform table decodes at "
            + candidates.map(\.path).joined(separator: ", "))
    }
}
