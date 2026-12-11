//
//  PlatformTableLocator.swift
//  SwiftStatsCore
//
//  Finds SwiftCodeMetrics' platform table without its bundle accessor
//  (M7b, design §1.4). `PlatformTable.bundled` reads `Bundle.module`, whose
//  generated accessor calls `fatalError` when
//  `SwiftCodeMetrics_SwiftCodeMetrics.bundle` isn't beside the binary, so
//  a copied `swiftstats` would crash on every scan. The locator looks in
//  the directories that accessor tries, and in the products folder holding
//  the image SwiftStatsCore is linked into (where the bundle sits under
//  `swift test`), for the Swift Build layout and then the native build
//  system's flat one, and decodes the first table it can. When none
//  decodes, the table is SwiftCodeMetrics' own fallback, `missing`, and the
//  scan says why, naming any table file that was there but didn't decode.
//

import Foundation
import SwiftCodeMetrics

/// Locates and decodes the platform table.
enum PlatformTableLocator {
    /// A table and where it came from.
    struct Located: Sendable {
        /// The table; SwiftCodeMetrics' empty `missing` table when none was
        /// found.
        let table: PlatformTable
        /// The JSON file it was decoded from; nil for a given table or a
        /// missing one.
        let file: URL?
        /// The missing-table warning, when the table is missing.
        let warnings: [ScanWarning]

        /// The table's SDK version (`27.2` for SwiftCodeMetrics 0.3.0), or
        /// `missing`.
        var sdkVersion: String {
            table.sdkVersion
        }
    }

    /// A class of SwiftStatsCore's, naming the image the SwiftCodeMetrics
    /// code is linked into, as the generated accessor's `BundleFinder`
    /// does. It holds nothing, so it is `Sendable`.
    final class Anchor: Sendable {
        deinit {
            // Nothing to release.
        }
    }

    /// The resource bundle's directory name.
    static let bundleName = "SwiftCodeMetrics_SwiftCodeMetrics.bundle"
    /// Where the table sits inside the bundle: the Swift Build layout,
    /// then the native build system's flat one.
    static let layouts = ["Contents/Resources/PlatformTable.json", "PlatformTable.json"]
    /// The table SwiftCodeMetrics itself falls back to when its bundle has
    /// none (`PlatformTable.swift`): platform names count as external.
    static let missing = PlatformTable(
        sdkVersion: "missing",
        types: [],
        protocols: [],
        freeFunctions: [],
        xcTest: [],
        xcTestFreeFunctions: []
    )

    /// The directories `.located` searches: those of the main bundle and
    /// of the bundle holding SwiftStatsCore.
    static var candidateDirectories: [URL] {
        candidateDirectories(main: Bundle.main, anchor: Bundle(for: Anchor.self))
    }

    /// The table `.located` finds, found once per process.
    static let located = locate(.candidates(candidateDirectories))

    /// The table `source` gives, and a warning when it is missing.
    static func locate(_ source: PlatformTableSource) -> Located {
        switch source {
        case .located:
            return located

        case .candidates(let directories):
            var undecodable: [URL] = []
            for directory in directories {
                for layout in layouts {
                    let file = directory.appendingPathComponent(bundleName).appendingPathComponent(layout)
                    if let table = decoded(file) {
                        return Located(table: table, file: file, warnings: [])
                    }
                    if FileManager.default.fileExists(atPath: file.path) {
                        undecodable.append(file)
                    }
                }
            }
            let warning = missingWarning(looked: directories, undecodable: undecodable)
            return Located(table: missing, file: nil, warnings: [warning])

        case .file(let file):
            guard let table = decoded(file) else {
                let undecodable = FileManager.default.fileExists(atPath: file.path) ? [file] : []
                let warning = missingWarning(looked: [file], undecodable: undecodable)
                return Located(table: missing, file: nil, warnings: [warning])
            }
            return Located(table: table, file: file, warnings: [])

        case .table(let table):
            return Located(table: table, file: nil, warnings: [])
        }
    }

    /// The directories searched for bundles `main` and `anchor`, in order,
    /// each once: `main`'s resources, `anchor`'s resources, `main`'s
    /// directory (the executable's, for a command-line tool), and, when
    /// `anchor` is another bundle, the directory holding it (the products
    /// folder, for `swift test`). A command-line tool's classes are in its
    /// main bundle, so it doesn't look in its executable's parent.
    static func candidateDirectories(main: Bundle, anchor: Bundle) -> [URL] {
        var directories = [main.resourceURL, anchor.resourceURL, main.bundleURL]
        if anchor.bundleURL.standardizedFileURL != main.bundleURL.standardizedFileURL {
            directories.append(anchor.bundleURL.deletingLastPathComponent())
        }
        var seen = Set<String>()
        return directories.compactMap { $0?.standardizedFileURL }.filter { seen.insert($0.path).inserted }
    }

    /// The warning a scan gives when no table was found in `looked`, naming
    /// the `undecodable` table files that were there but didn't decode.
    static func missingWarning(looked: [URL], undecodable: [URL]) -> ScanWarning {
        var places = looked.map(\.path).joined(separator: ", ")
        if !undecodable.isEmpty {
            places += "; couldn't decode " + undecodable.map(\.path).joined(separator: ", ")
        }
        let message = "SwiftCodeMetrics' platform table wasn't found beside swiftstats (looked in \(places)): "
            + "platform types count as external, and coupling records \"platform table: missing\", so it doesn't "
            + "compare with a scan that found the table. Copy \(bundleName) from the build's products folder "
            + "beside the binary."
        return ScanWarning(file: nil, message: message)
    }

    /// The table in `file`, or nil when it can't be read or decoded.
    private static func decoded(_ file: URL) -> PlatformTable? {
        guard let data = try? Data(contentsOf: file) else {
            return nil
        }
        return try? JSONDecoder().decode(PlatformTable.self, from: data)
    }
}
