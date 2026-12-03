//
//  KeyFault.swift
//  SwiftStatsCoreTests
//
//  Unknown or repeated keys put into a valid configuration at one level
//  (P11.3), and what the reader says of them, from PRD §10.1 ("other
//  unknown keys, at any level, ... are an error"), design §4.1.6 ("an
//  unknown key or a duplicate key is always refused, naming it") and the
//  reader's messages: unknown keys are named sorted, joined by commas, at
//  the top level bare, among the collector names, under a collector's
//  entry or swiftmutator's `options` by their full dotted path,
//  elsewhere after "under `<level>`".
//  Every key is read by its text, whatever its tag or quotes (U21). A key
//  repeated with the same YAML type and tag is refused by Yams as the
//  text is composed, naming it (`window` and `!!str window` are both
//  strings); one YAML reads as two keys reaches the reader, which refuses
//  a repeat by its text before reading any value. That is a key written
//  once after the tag `!t`, named as given more than once at the top
//  ("key(s) given more than once: k"), by its dotted path among the
//  collectors, in a collector's entry and in swiftmutator's `options`,
//  and "under `<level>`" elsewhere; or a key YAML reads as two types (`1`
//  plain, an integer, and `"1"` quoted, a string), named as given more
//  than once at the top and, since no known key is such a word, as
//  unknown at a nested level, where the reader checks for unknown keys
//  first. An unknown key may be tagged, named by its text, or one that
//  isn't text (a list or a mapping, U21), named in flow style (`[a, b]`,
//  `{a: b}`), its items and keys named alike.
//

/// Unknown or repeated keys at one level of a configuration.
struct KeyFault: Hashable, Sendable, CustomStringConvertible {
    /// What the fault puts in.
    enum Kind: Hashable, Sendable {
        /// One key, written twice, first and second as quoted, the second
        /// after `tag` when there is one.
        case duplicate(key: String, first: YAMLDraft.Quote, second: YAMLDraft.Quote, tag: String?)
        /// Keys no level of PRD §10.1 knows: scalars, lists or mappings.
        case unknown([YAMLDraft])
    }

    /// What reading the configuration gives.
    enum Expected: Hashable, Sendable {
        /// Yams' refusal of a repeated key, naming it.
        case duplicateInYAML(String)
        /// A configuration error with exactly this reason.
        case refused(String)
    }

    /// Key texts plain YAML reads as another type than a string, so the
    /// same text quoted is another key to Yams.
    static let typedKeys: Set<String> = ["1", "true"]
    /// The tag YAML gives a string written `!!str k`: the one a plain or
    /// quoted text key gets.
    static let stringTag = "!!str"

    /// The path of the mapping the keys go in; empty for the top level.
    let level: [String]
    /// What the fault puts in.
    let kind: Kind
    /// Where among that mapping's members the keys go.
    let position: Int

    /// The fault, for a failure's report.
    var description: String {
        switch kind {
        case let .duplicate(key, first, second, tag):
            return "\(key.debugDescription) repeated, \(first) then \(tag.map { $0 + " " } ?? "")\(second), at \(level)"

        case .unknown(let keys):
            return "unknown \(keys.map(\.flowText)) at \(level)"
        }
    }

    /// What reading a configuration holding the fault gives.
    var expected: Expected {
        switch kind {
        case let .duplicate(key, first, second, tag):
            let firstTag = Self.yamlTag(of: key, quote: first, tag: nil)
            guard firstTag != Self.yamlTag(of: key, quote: second, tag: tag) else {
                return .duplicateInYAML(key)
            }
            guard let top = level.first else {
                return .refused("key(s) given more than once: \(key)")
            }
            guard Self.typedKeys.contains(key) == false else {
                return .refused(Self.unknownReason([key], at: level))
            }
            let path = level.joined(separator: ".")
            guard top == "collectors" else {
                return .refused("key(s) under `\(path)` given more than once: \(key)")
            }
            return .refused("key(s) given more than once: \(path).\(key)")

        case .unknown(let keys):
            return .refused(Self.unknownReason(keys.map(Self.keyName), at: level))
        }
    }

    /// The tag Yams gives a key spelled `key`, written as `quote` says
    /// after `tag`: that tag, a plain typed word's type, else a string's.
    /// Two spellings of one text with different tags are two keys to Yams,
    /// which leaves the repeat to the reader.
    static func yamlTag(of key: String, quote: YAMLDraft.Quote, tag: String?) -> String {
        if let tag {
            return tag
        }
        return quote == .plain && typedKeys.contains(key) ? "typed " + key : stringTag
    }

    /// `key` as the reader names it (PRD §10.1, U21): a scalar by its text,
    /// whatever its tag, a list or a mapping in flow style, `[a, b]` or
    /// `{a: b}`, its items and keys named alike, a member with no value
    /// naming it `~`.
    static func keyName(_ key: YAMLDraft) -> String {
        switch key {
        case .mapping(let members):
            let pairs = members.map { member in keyName(member.key) + ": " + (member.value.map(keyName) ?? "~") }
            return "{" + pairs.joined(separator: ", ") + "}"

        case .raw(let text), .scalar(let text, _):
            return text

        case .sequence(let items):
            return "[" + items.map(keyName).joined(separator: ", ") + "]"

        case .tagged(_, let node):
            return keyName(node)
        }
    }

    /// The reason naming `keys` as unknown at `level`.
    static func unknownReason(_ keys: [String], at level: [String]) -> String {
        let names = Set(keys).sorted()
        guard let first = level.first else {
            return "unknown key(s): " + names.joined(separator: ", ")
        }
        guard first == "collectors" else {
            return "unknown key(s) under `\(level.joined(separator: "."))`: " + names.joined(separator: ", ")
        }
        let prefix = level.joined(separator: ".") + "."
        return "unknown key(s): " + names.map { prefix + $0 }.joined(separator: ", ")
    }

    /// `members` with the fault put in: each unknown key, valued `1`, at
    /// `position` in the mapping at `level` (made if missing); or the
    /// repeated key's members there, every member already holding it
    /// removed first, the second after its tag if it has one.
    func applied(to members: [YAMLDraft.Member]) -> [YAMLDraft.Member] {
        let value = YAMLDraft.text("1")
        switch kind {
        case let .duplicate(key, first, second, tag):
            let secondKey = YAMLDraft.scalar(key, second)
            let cleared = YAMLDraft.removing(at: level + [key], in: members)
            let once = YAMLDraft.inserting(
                YAMLDraft.Member(key: .scalar(key, first), value: value),
                at: position,
                under: level,
                in: cleared
            )
            return YAMLDraft.inserting(
                YAMLDraft.Member(key: tag.map { .tagged($0, secondKey) } ?? secondKey, value: value),
                at: position + 1,
                under: level,
                in: once
            )

        case .unknown(let keys):
            return keys.reduce(members) { edited, key in
                YAMLDraft.inserting(YAMLDraft.Member(key: key, value: value), at: position, under: level, in: edited)
            }
        }
    }
}
