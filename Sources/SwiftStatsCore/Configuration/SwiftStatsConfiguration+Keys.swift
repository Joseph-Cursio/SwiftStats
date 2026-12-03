//
//  SwiftStatsConfiguration+Keys.swift
//  SwiftStatsCore
//
//  How `.swiftstats.yml`'s readers look a key up and name the keys they
//  refuse (PRD §10.1). A key whose value is YAML null reads exactly as
//  if it were missing, at every level: every reader looks its keys up
//  here, so none of them sees a null value, and the collectors' names,
//  read in a loop, skip a null entry. Null is what Yams reads as null:
//  a plain (unquoted) value that is empty, `~`, `null`, `Null` or
//  `NULL`, whatever its tag, so `!!str null` is null too; a quoted
//  `'null'` is the text. A key must be text, a scalar: one that is a
//  list or a mapping (`[a, b]: c`, `? {a: b}`) is an unknown key in
//  every mapping a reader reads, among the collectors' names too, named
//  in flow style, `[a, b]`; an `options` no reader reads yet, any
//  collector's but swiftmutator's, isn't checked. A plain `1`, `true` or
//  `~` key is a scalar, read by its text.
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

    /// The keys of `mapping` not in `allowed`, sorted and each named once:
    /// a scalar key by its text, any other key, which is never text, by
    /// `keyName(_:)`.
    static func unknownKeys(in mapping: Node.Mapping, allowed: Set<String>) -> [String] {
        let texts = keyTexts(of: mapping).filter { allowed.contains($0) == false }
        return Set(texts + nonTextKeys(in: mapping)).sorted()
    }

    /// The keys of `mapping` that aren't text (lists and mappings), named
    /// by `keyName(_:)`, sorted and each named once.
    static func nonTextKeys(in mapping: Node.Mapping) -> [String] {
        Set(mapping.keys.filter { $0.scalar == nil }.map(keyName)).sorted()
    }

    /// The texts of `mapping`'s scalar keys, in order; a key that isn't
    /// text is left out, since it is refused as unknown.
    static func keyTexts(of mapping: Node.Mapping) -> [String] {
        mapping.keys.compactMap { $0.scalar?.string }
    }

    /// `key` as errors name it: a scalar by its text, a list or a mapping
    /// in flow style (`[a, b]`, `{a: b}`), its items and keys named alike.
    static func keyName(_ key: Node) -> String {
        switch key {
        case .scalar(let scalar):
            return scalar.string

        case .sequence(let sequence):
            return "[" + sequence.map(keyName).joined(separator: ", ") + "]"

        case .mapping(let mapping):
            return "{" + mapping.map { keyName($0.key) + ": " + keyName($0.value) }.joined(separator: ", ") + "}"

        case .alias(let alias):
            return "*" + alias.anchor.rawValue
        }
    }
}
