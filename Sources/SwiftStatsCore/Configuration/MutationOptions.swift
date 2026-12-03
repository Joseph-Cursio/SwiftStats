//
//  MutationOptions.swift
//  SwiftStatsCore
//
//  `collectors.swiftmutator.options` (M6, design §1.1): `workers` and
//  `timeout`, passed to `swift-mutator run` as `--workers` and `--timeout`.
//  `options` is the key PRD §10.1 reserves for per-collector settings;
//  swiftmutator is the first collector to read it, and any other key under
//  it, or either key given twice by its text, is an error. Like every
//  other number in the file, each is read from its text, quoted or plain,
//  with Swift's grammar (`Int`, `Double`), not as a YAML 1.1 number:
//  `"4"` and `4` are 4 workers, `010` is 10, and `0x10`, `1_000` and
//  `1:30` aren't whole numbers; `'30'` and `3e1` are 30 seconds.
//

import Yams

/// Reads the SwiftMutator collector's `options`.
enum MutationOptions {
    /// The keys `options` may hold.
    static let keys: Set<String> = ["timeout", "workers"]
    /// The longest per-mutant time limit accepted, in seconds: a day.
    static let longestTimeout: Double = 86_400

    /// The workers and timeout `value` gives, each nil when absent or null;
    /// an absent or null `options` gives neither. `path` names the
    /// configuration file in errors.
    static func parse(_ value: Node?, path: String) throws -> (workers: Int?, timeout: Double?) {
        guard let value else {
            return (nil, nil)
        }
        let key = "collectors.\(MutationAdapter.name).options"
        guard let mapping = value.mapping else {
            throw ScanError.configurationInvalid(path, "`\(key)` must be a mapping of workers and timeout")
        }
        let unknown = SwiftStatsConfiguration.unknownKeys(in: mapping, allowed: keys)
        guard unknown.isEmpty else {
            let listed = unknown.map { "\(key).\($0)" }.joined(separator: ", ")
            throw ScanError.configurationInvalid(path, "unknown key(s): \(listed)")
        }
        try SwiftStatsConfiguration.refuseRepeats(in: mapping, under: key, path: path)
        return (
            try workers(SwiftStatsConfiguration.value("workers", in: mapping), key: "\(key).workers", path: path),
            try timeout(SwiftStatsConfiguration.value("timeout", in: mapping), key: "\(key).timeout", path: path)
        )
    }

    /// A whole number of at least 1, read from the text as `Int` reads
    /// it, nil when absent, or an error naming `key`.
    private static func workers(_ value: Node?, key: String, path: String) throws -> Int? {
        guard let value else {
            return nil
        }
        guard let count = value.scalar.flatMap({ Int($0.string) }), count >= 1 else {
            throw ScanError.configurationInvalid(path, "`\(key)` must be a whole number of at least 1")
        }
        return count
    }

    /// A number of seconds above 0 and at most a day, read from the text as
    /// `Double` reads it, nil when absent, or an error naming `key`.
    private static func timeout(_ value: Node?, key: String, path: String) throws -> Double? {
        guard let value else {
            return nil
        }
        // NaN fails both comparisons; infinity fails the second.
        guard let seconds = value.scalar.flatMap({ Double($0.string) }), seconds > 0, seconds <= longestTimeout else {
            throw ScanError.configurationInvalid(
                path,
                "`\(key)` must be a number of seconds above 0 and at most \(Int(longestTimeout))"
            )
        }
        return seconds
    }
}
