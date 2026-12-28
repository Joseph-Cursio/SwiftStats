//
//  ConfigGen+Keys.swift
//  SwiftStatsCoreTests
//
//  Key faults for P11.3: at one level of a valid configuration (the top,
//  `history`, `history.coupling`, `signals`, a ranked signal, two
//  limit-taking signals, a built and an unbuilt collector's entry,
//  swiftmutator's `options`, and the collector names; the top level most,
//  where the reader's own repeat check lies), one or two unknown
//  keys (near misses of known ones, an accented word, a space, a colon, a
//  leading `-` or `#`, a merge key, the words plain YAML reads as an
//  integer or a boolean, each sometimes after a tag, `!t` or `!!str`, and
//  keys that aren't text: a list or a mapping, empty or not, one holding a
//  known key), or one key written twice: a known key of that level, the
//  second time sometimes after a tag, or a word plain YAML reads as
//  another type, each time plain, single- or double-quoted. Unknown
//  collector names are accepted with a warning (PRD §10.1), so among the
//  collector names an unknown key is always one that isn't text, which
//  is refused there too (U21). The known keys of each level are written
//  here from PRD §10.1.
//

import PropertyBased

/// Generators of key faults.
extension ConfigGen {
    /// The keys PRD §10.1 gives `history`.
    static let historyKeys = [
        "window", "fix_patterns", "fix_exclude_patterns", "fix_body_patterns", "fix_body_exclude_patterns",
        "fix_branch_patterns", "repeat_window", "half_life", "bulk_files", "ignore_revs", "coupling"
    ]
    /// The signals PRD §8 and §10.1 configure.
    static let signalNames = [
        "hotspot", "bug-prone", "clone-hotspot", "weak-tests", "genuinely-under-tested", "uneven-clone-mutation",
        "hidden-coupling"
    ]
    /// The levels a fault goes in, and the keys PRD §10.1 gives each.
    static let keyLevels: [(path: [String], known: [String])] = [
        ([], ["excluded", "generated", "collectors", "store", "history", "signals"]),
        (["history"], historyKeys),
        (["history", "coupling"], ["min_support"]),
        (["signals"], signalNames),
        (["signals", "hotspot"], ["threshold"]),
        (["signals", "genuinely-under-tested"], ["coverage", "score", "mutants", "ratio"]),
        (["signals", "uneven-clone-mutation"], ["high", "low", "mutants"]),
        (["collectors", "swiftlint"], ["enabled", "path", "options"]),
        (["collectors", "jazzy"], ["enabled", "path", "options"]),
        (["collectors", "swiftmutator", "options"], ["workers", "timeout"]),
        (["collectors"], collectorNames)
    ]
    /// The levels a fault is drawn at, by index into `keyLevels`: the top
    /// level three times, since only there does the reader itself refuse
    /// a repeat (of a key YAML reads as two types: Yams refuses the rest),
    /// and that repeat came in 3 faults of 1,000 when every level was
    /// drawn alike (step 14's first meta-test).
    static let levelChoices = [0, 0] + Array(keyLevels.indices)
    /// The collector names, where an unknown name that is text is accepted
    /// with a warning, so only keys that aren't text are drawn unknown.
    static let namesLevel = ["collectors"]
    /// Keys no level knows, distinct even compared canonically.
    static let unknownNames = [
        "exclude", "Excluded", "stores", "histroy", "windows", "thresholds", "enable", "paths", "Workers", "time_out",
        "caf\u{E9}", "a b", "x:y", "-x", "#x", "<<", "1", "true"
    ]
    /// Keys that aren't text, so unknown at every level (U21): lists and
    /// mappings, empty or holding known keys.
    static let nonTextKeys: [YAMLDraft] = [
        .sequence([.text("excluded")]), .sequence([.text("a"), .text("b")]), .sequence([]),
        .mapping([YAMLDraft.member("window", .text("1d"))]), .mapping([])
    ]
    /// The unknown keys a fault picks from, by index: `unknownNames`, then
    /// `nonTextKeys`.
    static let unknownChoices = Array(0..<(unknownNames.count + nonTextKeys.count))
    /// How a key is written.
    static let quotes: [YAMLDraft.Quote] = [.plain, .single, .double]
    /// The tags a key is written after, by half: none, `!t`, which YAML
    /// reads as another key than the untagged text, or `!!str`, which it
    /// reads as the same key. A repeated word YAML reads as two types is
    /// never tagged, so those repeats come as often as before
    /// (`ConfigurationPBT.keyRuns`).
    static let keyTags: [String?] = [nil, nil, "!t", KeyFault.stringTag]
    /// How many unknown keys a fault puts in.
    static let unknownCount = 1...2
    /// The share of faults that repeat a key.
    static let duplicateRate: Float = 0.5

    /// A key fault at a level.
    static let keyFault = zip(
        Pick.element(of: levelChoices),
        Gen.bool(duplicateRate),
        Pick.element(of: unknownChoices).array(of: unknownCount),
        Pick.element(of: quotes).array(of: unknownCount),
        Pick.element(of: keyTags).array(of: unknownCount),
        Gen<Int>.value(in: 0...choiceSpread),
        Pick.element(of: quotes),
        Pick.element(of: quotes),
        Pick.element(of: keyTags),
        Gen<Int>.value(in: 0...choiceSpread)
    )
    .map { levelIndex, repeats, choices, nameQuotes, nameTags, keyChoice, firstQuote, secondQuote, tag, position in
        let level = keyLevels[levelIndex]
        guard repeats else {
            let picks = level.path == namesLevel
                ? choices.map { unknownNames.count + $0 % nonTextKeys.count }
                : choices
            var seen = Set<String>()
            let spellings = zip(nameQuotes + nameQuotes, nameTags + nameTags)
            let keys = zip(picks, spellings).compactMap { choice, spelling -> YAMLDraft? in
                let key = unknownKey(choice, quote: spelling.0, tag: spelling.1)
                return seen.insert(KeyFault.keyName(key)).inserted ? key : nil
            }
            return KeyFault(level: level.path, kind: .unknown(keys), position: position)
        }
        // The words YAML reads as two types are listed twice, so a repeat
        // takes one about two times in five.
        let typed = KeyFault.typedKeys.sorted()
        let candidates = level.path == namesLevel ? level.known : level.known + typed + typed
        let key = candidates[keyChoice % candidates.count]
        let first = quote(firstQuote, for: key)
        let second = quote(secondQuote, for: key)
        let secondTag = KeyFault.typedKeys.contains(key) ? nil : tag
        let kind = KeyFault.Kind.duplicate(key: key, first: first, second: second, tag: secondTag)
        return KeyFault(level: level.path, kind: kind, position: position)
    }

    /// A configuration holding a key fault, laid out.
    static let keyFaultCase = zip(valid, keyFault, layout)
        .map { members, fault, layout in KeyFaultCase(members: members, fault: fault, layout: layout) }

    /// The unknown key `choice` picks: a name of `unknownNames` written as
    /// `quote` says, after `tag` if there is one, or a key of
    /// `nonTextKeys`.
    static func unknownKey(_ choice: Int, quote: YAMLDraft.Quote, tag: String?) -> YAMLDraft {
        guard choice < unknownNames.count else {
            return nonTextKeys[choice - unknownNames.count]
        }
        let key = keyScalar(unknownNames[choice], quote: quote)
        return tag.map { .tagged($0, key) } ?? key
    }

    /// `text` as a key written as `quote` says, double-quoted when it
    /// can't be written plain.
    static func keyScalar(_ text: String, quote: YAMLDraft.Quote) -> YAMLDraft {
        .scalar(text, Self.quote(quote, for: text))
    }

    /// `quote`, or double quotes when `quote` is plain and `text` can't be
    /// written plain.
    static func quote(_ quote: YAMLDraft.Quote, for text: String) -> YAMLDraft.Quote {
        quote == .plain && YAMLText.isPlainSafe(text) == false ? .double : quote
    }
}
