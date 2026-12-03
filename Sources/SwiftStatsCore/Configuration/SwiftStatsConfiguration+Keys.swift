//
//  SwiftStatsConfiguration+Keys.swift
//  SwiftStatsCore
//
//  How `.swiftstats.yml`'s readers look a key up (PRD §10.1). A key whose
//  value is YAML null reads exactly as if it were missing, at every
//  level: every reader looks its keys up here, so none of them sees a
//  null value, and the collectors' names, read in a loop, skip a null
//  entry. Null is what Yams reads as null: a plain (unquoted) value
//  that is empty, `~`, `null`, `Null` or `NULL`, whatever its tag, so
//  `!!str null` is null too; a quoted `'null'` is the text.
//

import Yams

extension SwiftStatsConfiguration {
    /// The value `key` holds in `mapping`; nil when the key is missing or
    /// its value is YAML null (plain, empty or `~`, `null`, `Null` or
    /// `NULL`, whatever its tag), which reads as the key missing.
    static func value(_ key: String, in mapping: Node.Mapping) -> Node? {
        guard let value = mapping[key], value.null == nil else {
            return nil
        }
        return value
    }
}
