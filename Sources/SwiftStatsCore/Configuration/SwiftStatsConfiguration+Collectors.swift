//
//  SwiftStatsConfiguration+Collectors.swift
//  SwiftStatsCore
//
//  The `collectors` key (PRD §10.1, §7.16): per collector, `enabled` and
//  `path`, though a collector SwiftStats runs in process takes no `path`;
//  the coverage and swiftmutator collectors also take `arguments` (M5, M6),
//  and swiftmutator reads `options` (`workers`, `timeout`; M6). The T1
//  group's `build` takes no `path` either, since it uses the coverage
//  collector's `swift` (M7). `options` under any other collector, and
//  collectors no milestone has built yet, are accepted with a warning;
//  such an `options` isn't read, so its keys aren't checked, and a list
//  or mapping key in it, or a key repeated by its text, is no error. Any
//  other key is an error. A collector named with no value, and a key of
//  its entry given null, read as missing: no settings and no warning. A
//  collector name that isn't text (a list or a mapping) is an unknown
//  key, an error naming it by its dotted path in flow style
//  (`collectors.[a]`); a plain `1`, `true` or `~` is read by its text,
//  a collector no milestone has built. A collector, or a key of its
//  entry or of swiftmutator's `options`, named twice by its text is an
//  error naming it by its dotted path.
//

import Yams

extension SwiftStatsConfiguration {
    /// Collectors SwiftStats runs.
    static let builtCollectors: Set<String> = [
        "build", "coverage", "dependencies", "index", "periphery", "swiftclonedetector", "swifteffectinference",
        "swiftinferproperties", "swiftlint", "swiftmutator", "swiftprojectlint"
    ]
    /// Keys a collector's entry may hold.
    private static let collectorKeys: Set<String> = ["arguments", "enabled", "options", "path"]
    /// Collectors whose entry may hold `arguments`.
    private static let argumentCollectors: Set<String> = [CoverageAdapter.name, MutationAdapter.name]
    /// Collectors that read their entry's `options`.
    private static let optionCollectors: Set<String> = [MutationAdapter.name]
    /// Collectors SwiftStats runs in process, which take no `path`.
    private static let inProcessCollectors: Set<String> = ["index", "swifteffectinference"]

    /// The settings `value` gives each collector, and the keys it holds that
    /// nothing reads yet, as `collectors.<name>[.options]`. A collector
    /// whose entry is null is left out, as if it weren't named; a name that
    /// isn't text is refused as an unknown key.
    static func collectorSettings(
        _ value: Node?,
        path: String
    ) throws -> (settings: [String: CollectorSettings], unused: Set<String>) {
        guard let value else {
            return ([:], [])
        }
        guard let mapping = value.mapping else {
            throw ScanError.configurationInvalid(path, "`collectors` must be a mapping of collector names")
        }
        let nonText = nonTextKeys(in: mapping)
        guard nonText.isEmpty else {
            let names = nonText.map { "collectors.\($0)" }.joined(separator: ", ")
            throw ScanError.configurationInvalid(path, "unknown key(s): \(names)")
        }
        try refuseRepeats(in: mapping, under: "collectors", path: path)
        var settings: [String: CollectorSettings] = [:]
        var unused = Set<String>()
        for (key, entry) in mapping {
            let name = keyName(key)
            guard entry.null == nil else {
                continue
            }
            let entryMapping = try collectorMapping(entry, name: name, path: path)
            let setting = { (key: String) in Self.value(key, in: entryMapping) }
            if setting("options") != nil, optionCollectors.contains(name) == false {
                unused.insert("collectors.\(name).options")
            }
            guard builtCollectors.contains(name) else {
                unused.insert("collectors.\(name)")
                continue
            }
            let options = optionCollectors.contains(name)
                ? try MutationOptions.parse(setting("options"), path: path)
                : (workers: nil, timeout: nil)
            settings[name] = CollectorSettings(
                enabled: try flag(setting("enabled"), key: "collectors.\(name).enabled", path: path),
                path: try text(setting("path"), key: "collectors.\(name).path", path: path),
                arguments: try CoverageArguments.parse(setting("arguments"), name: name, path: path),
                workers: options.workers,
                timeout: options.timeout
            )
        }
        return (settings, unused)
    }

    /// The entry for collector `name`, not null, as a mapping holding only
    /// known keys, each once.
    private static func collectorMapping(_ entry: Node, name: String, path: String) throws -> Node.Mapping {
        guard let mapping = entry.mapping else {
            throw ScanError.configurationInvalid(path, "`collectors.\(name)` must be a mapping")
        }
        let unknown = unknownKeys(in: mapping, allowed: collectorKeys)
        guard unknown.isEmpty else {
            let names = unknown.map { "collectors.\(name).\($0)" }.joined(separator: ", ")
            throw ScanError.configurationInvalid(path, "unknown key(s): \(names)")
        }
        try refuseRepeats(in: mapping, under: "collectors.\(name)", path: path)
        if argumentCollectors.contains(name) == false, Self.value("arguments", in: mapping) != nil {
            throw ScanError.configurationInvalid(
                path,
                "`collectors.\(name).arguments`: only the coverage and swiftmutator collectors take arguments"
            )
        }
        if inProcessCollectors.contains(name), Self.value("path", in: mapping) != nil {
            throw ScanError.configurationInvalid(
                path,
                "`collectors.\(name).path`: a collector SwiftStats runs itself has no path"
            )
        }
        if name == BuildAdapter.name, Self.value("path", in: mapping) != nil {
            throw ScanError.configurationInvalid(path, "`collectors.\(name).path`: \(BuildAdapter.pathError)")
        }
        return mapping
    }

    /// A boolean, true when absent, or an error naming `key`.
    private static func flag(_ value: Node?, key: String, path: String) throws -> Bool {
        guard let value else {
            return true
        }
        guard let flag = value.bool else {
            throw ScanError.configurationInvalid(path, "`\(key)` must be true or false")
        }
        return flag
    }

    /// A string, nil when absent, or an error naming `key`.
    private static func text(_ value: Node?, key: String, path: String) throws -> String? {
        guard let value else {
            return nil
        }
        guard let string = value.scalar?.string else {
            throw ScanError.configurationInvalid(path, "`\(key)` must be a path")
        }
        return string
    }
}
