//
//  DifferentialExport.swift
//  SwiftStatsCoreTests
//
//  Where the differential exporter writes, and from which seed it draws
//  (design §6; the format is `DifferentialExportTests`' doc comment).
//  `SWIFTSTATS_DIFFERENTIAL_EXPORT` names the export folder, which the
//  exporter only writes when it is set and not empty, and only at an
//  absolute path (a relative one would resolve against the package root,
//  under `swift test` the working directory); each mode gets a folder of its
//  own under it, emptied first when an earlier export of that mode wrote
//  it (its manifest names the mode) and refused otherwise, so nothing
//  else is ever removed. `SWIFTSTATS_DIFFERENTIAL_SEED`, when set, is the
//  base seed (the engine's base64 form of a `Xoshiro` state); otherwise
//  each mode draws from its own fixed seed. These are the variables' only
//  readers.
//

import Foundation
import PropertyBased

/// The export folder, the seed and the files the exporter writes.
enum DifferentialExport {
    /// A refusal to export, naming why.
    struct Refusal: Error, CustomStringConvertible {
        /// Why.
        let description: String
    }

    /// The variable naming the export folder.
    static let folderVariable = "SWIFTSTATS_DIFFERENTIAL_EXPORT"
    /// The variable naming a base seed.
    static let seedVariable = "SWIFTSTATS_DIFFERENTIAL_SEED"
    /// The format's version, which a change to the case files raises.
    static let format = 1
    /// The cases a mode draws at scale 1 (design §6, done-when 8), but for
    /// `crosscheck`, which has counts of its own.
    static let baseCases = 2_000
    /// The attempts allowed per draw: only a surrogate scalar, or a
    /// surrogate shrunk into, makes a generator reject a value, so a few
    /// are always enough.
    static let attempts = 100
    /// The manifest's file name.
    static let manifestName = "manifest.json"
    /// The case index's file name.
    static let casesName = "cases.jsonl"
    /// The options every JSON value is written with.
    static let jsonOptions: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]

    /// The export folder's path, when the variable is set and not empty.
    static let folderPath = ProcessInfo.processInfo.environment[folderVariable].flatMap { path in
        path.isEmpty ? nil : path
    }

    /// The cases such a mode draws at this process's scale.
    static var cases: Int {
        PBTBudget.runs(baseCases)
    }

    /// An empty folder for `mode` under the export folder: created, or
    /// emptied when an earlier export of `mode` wrote it.
    static func prepare(_ mode: String) throws -> URL {
        guard let folderPath else {
            throw Refusal(description: "\(folderVariable) is not set")
        }
        guard folderPath.hasPrefix("/") else {
            throw Refusal(description: "\(folderVariable) is not an absolute path: \(folderPath)")
        }
        let modeFolder = URL(fileURLWithPath: folderPath, isDirectory: true)
            .appendingPathComponent(mode, isDirectory: true)
        let manager = FileManager.default
        if manager.fileExists(atPath: modeFolder.path) {
            let manifest = modeFolder.appendingPathComponent(manifestName)
            let written = (try? Data(contentsOf: manifest))
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            guard written?["mode"] as? String == mode else {
                throw Refusal(description: "\(modeFolder.path) exists and holds no \(mode) export's manifest")
            }
            try manager.removeItem(at: modeFolder)
        }
        try manager.createDirectory(at: modeFolder, withIntermediateDirectories: true)
        return modeFolder
    }

    /// The base seed: the seed variable's state, else `fallback`.
    static func seed(fallback: Xoshiro) throws -> Xoshiro {
        guard let text = ProcessInfo.processInfo.environment[seedVariable] else {
            return fallback
        }
        guard let seed = Xoshiro(seed: text) else {
            throw Refusal(description: "\(seedVariable) is not a base64 Xoshiro state: \(text)")
        }
        return seed
    }

    /// Case `number`'s id: the number, zero-padded to the digits of `count`.
    static func identifier(_ number: Int, of count: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, String(count).count - digits.count)) + digits
    }

    /// `value` as one line of JSON.
    static func line(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: jsonOptions)
        guard let text = String(bytes: data, encoding: .utf8) else {
            throw Refusal(description: "a case's JSON isn't UTF-8")
        }
        return text
    }

    /// Writes `lines` as `folder`'s case index, one per line.
    static func writeCases(_ lines: [String], in folder: URL) throws {
        try Data((lines.map { $0 + "\n" }.joined()).utf8).write(to: folder.appendingPathComponent(casesName))
    }

    /// Writes `folder`'s manifest, last, so an export cut short has none:
    /// the mode, the format, the base seed, how many cases, the scale and
    /// the generator drawn.
    static func writeManifest(mode: String, seed: Xoshiro, cases: Int, generator: String, in folder: URL) throws {
        let manifest: [String: Any] = [
            "mode": mode,
            "format": format,
            "seed": seed.currentSeed,
            "cases": cases,
            "casesFile": casesName,
            "scale": PBTBudget.scale,
            "generator": generator
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: jsonOptions.union(.prettyPrinted))
        try data.write(to: folder.appendingPathComponent(manifestName))
    }
}
