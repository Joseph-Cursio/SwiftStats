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
//  `'null'` is the text. An item of a list has no key to be missing, so
//  a null one is an error (`itemText`). A key must be text, a scalar: one that is a
//  list or a mapping (`[a, b]: c`, `? {a: b}`) is an unknown key in
//  every mapping a reader reads, among the collectors' names too, named
//  in flow style, `[a, b]`; an `options` no reader reads yet, any
//  collector's but swiftmutator's, isn't checked. A key is read by its
//  text everywhere, whatever its tag or quotes (`!t excluded` is
//  `excluded`; a plain `1`, `true` or `~` is a scalar read by its text
//  too), so a key given twice by its text is refused as repeated in
//  every mapping a reader reads, before any value is read, even where
//  YAML reads the two as different keys. A repeat YAML reads as one key
//  twice, the same text with the same tag, never gets here: Yams refuses
//  it as the file is composed, and `parse` reports it as invalid YAML.
//  Keys are named in NFC by their bytes (`NFC.precedes`, decided
//  2026-12-08), the order of the `String ==` that finds a repeat.
//

import Yams

extension SwiftStatsConfiguration {
    /// The value of the key whose text is `key` in `mapping`, whatever its
    /// tag or quotes; nil when no key has that text or its value is YAML
    /// null (plain, empty or `~`, `null`, `Null` or `NULL`, whatever its
    /// tag), which reads as the key missing. Callers have refused a key
    /// given twice by its text, so at most one has it.
    static func value(_ key: String, in mapping: Node.Mapping) -> Node? {
        guard let value = mapping.first(where: { $0.key.scalar?.string == key })?.value, value.null == nil else {
            return nil
        }
        return value
    }

    /// The text of `item`, one of a list's items; nil when it isn't text: a
    /// list, a mapping or YAML null, which Yams gives as a scalar whose
    /// text is its spelling (`~`, `null`), a valid glob or pattern.
    static func itemText(_ item: Node) -> String? {
        item.null == nil ? item.scalar?.string : nil
    }

    /// The texts of `mapping`'s keys given more than once, whatever their
    /// tags or quotes, sorted and each named once.
    static func repeatedKeys(in mapping: Node.Mapping) -> [String] {
        let keys = keyTexts(of: mapping)
        return Set(keys.filter { key in keys.filter { $0 == key }.count > 1 }).sorted(by: NFC.precedes)
    }

    /// The keys of `mapping` not in `allowed`, sorted and each named once:
    /// a scalar key by its text, any other key, which is never text, by
    /// `keyName(_:)`.
    static func unknownKeys(in mapping: Node.Mapping, allowed: Set<String>) -> [String] {
        let texts = keyTexts(of: mapping).filter { allowed.contains($0) == false }
        return Set(texts + nonTextKeys(in: mapping)).sorted(by: NFC.precedes)
    }

    /// The keys of `mapping` that aren't text (lists and mappings), named
    /// by `keyName(_:)`, sorted and each named once.
    static func nonTextKeys(in mapping: Node.Mapping) -> [String] {
        Set(mapping.keys.filter { $0.scalar == nil }.map(keyName)).sorted(by: NFC.precedes)
    }

    /// Throws, naming each key by `prefix`, a dot and its text (the
    /// dotted path a collector's keys are named by), when `mapping` gives
    /// a key more than once by its text.
    static func refuseRepeats(in mapping: Node.Mapping, under prefix: String, path: String) throws {
        let repeated = repeatedKeys(in: mapping)
        guard repeated.isEmpty else {
            let names = repeated.map { "\(prefix).\($0)" }.joined(separator: ", ")
            throw ScanError.configurationInvalid(path, "key(s) given more than once: \(names)")
        }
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
