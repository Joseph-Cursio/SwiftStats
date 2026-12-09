import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of reading `.swiftstats.yml` (PRD §10.1, design §4.1.6):
/// any YAML text reads as a configuration or a configuration error naming
/// the file, never traps, and a valid configuration reads, one holding
/// keys given null as the one without them, and one holding a tagged key
/// as the one without the tag (P11.1); each
/// bound PRD §10.1 states accepts its edge, read as written, and refuses
/// one step outside it and beyond, naming the key, whatever the style
/// (P11.2); and an unknown key, or a key given twice, at any level is
/// refused, naming it (P11.3). Each is asserted on
/// `SwiftStatsConfiguration.parse(_:path:)`, the reader `load` calls once
/// the file is read as UTF-8. The fixed
/// examples are in `ConfigurationTests` and the per-collector suites;
/// each property here has its own, calling its shared check, and
/// meta-tests that feed a planted defect's reading to that check.
@Suite("Configuration: properties", .tags(.pbt))
struct ConfigurationPBT {
    /// What reading a text gives.
    typealias Read = Result<SwiftStatsConfiguration, any Error>

    /// The path every text is read as, which its errors must name.
    static let file = "c.yml"

    /// P11.1's base runs, over the engine's 100: drawing and reading one
    /// text costs about half a millisecond, and a valid one is read
    /// again without its keys given null, and again without its tag when
    /// it has one. The rarest antecedents, a valid configuration with a
    /// quoted `workers` or one with a leading zero, came in 3,314 and
    /// 3,314 of 200,000 texts drawn from 200 seeds (1.66% each, fewer
    /// than when one valid draft in two gave one key null, since a key
    /// given null may now be `workers` or a mapping holding it; at least
    /// 1.57% at 99.9% confidence; the meta-test's one seed gives the
    /// counts `ConfigGenTests` pins). Design D14: `(1 - 0.0157)^900`,
    /// about 6.6 * 10^-7, is the most a run misses one; 700 runs would
    /// miss it about 1.6 * 10^-5 of the time, and 874 is the fewest under
    /// 10^-6. An anchored section and its alias came in 3.6%, flow style
    /// from the top in 3.6%, and a base-60 `workers` past `Int`, the input
    /// on which Yams' reading trapped (B30), in 3.7%. The paths given null
    /// were measured again when v0.2.19 added `history.fix_body_patterns`
    /// and `history.fix_body_exclude_patterns` (36 paths, not 34), over
    /// 200,000 texts from 200 other seeds, where the two rarest
    /// antecedents above came in 3,338 and 3,478 (at least 1.58% at 99.9%
    /// confidence, so the bound above holds). The rarest, `collectors`,
    /// came in 2,351 texts (1.18%: it is dropped when drawn after a key
    /// inside it), so a run misses it about 2.4 * 10^-5 of the time;
    /// `history`, which now holds eleven such keys, in 2,383 (1.19%),
    /// missed about 2.1 * 10^-5; every other path came in 2,905 or more
    /// (`signals`), and each key whose collector doesn't take it
    /// (`collectors.swiftlint.arguments`, `collectors.index.path`,
    /// `collectors.build.path`, `collectors.jazzy.options`) in 3,593 or
    /// more (1.80%), missed about 8 * 10^-8.
    static let anyRuns = 900
    /// What P11.1's tally counts for a valid configuration.
    static let validText = "a valid configuration"
    /// What it counts for a value spelled oddly.
    static let oddSpelling = "a value spelled oddly"
    /// What it counts for a base-60 `workers` past `Int`, which trapped
    /// Yams' reading (B30) and is refused since U22.
    static let baseSixtyWorkers = "a base-60 workers past Int"
    /// What it counts for a value of another type.
    static let otherType = "a value of another type"
    /// What it counts for an `arguments` list that isn't `--skip` pairs.
    static let badArguments = "arguments that aren't --skip pairs"
    /// What it counts for a valid configuration with a collector's
    /// `arguments` given no value.
    static let nullArguments = "a valid configuration with arguments given no value"
    /// What it counts for one with swiftmutator's `options` given no value.
    static let nullOptions = "a valid configuration with options given no value"
    /// What it counts for one with swiftmutator's `workers` quoted, which
    /// a reader taking YAML's integer refuses (B33).
    static let quotedWorkers = "a valid configuration with a quoted workers"
    /// What it counts for one with a `workers` with a leading zero, which
    /// YAML 1.1 reads in octal or not at all.
    static let zeroLedWorkers = "a valid configuration with a workers with a leading zero"
    /// What it counts for an empty configuration after a document start,
    /// which YAML reads as a null document.
    static let emptyDocument = "an empty configuration after a document start"
    /// What it counts for a valid configuration holding a key given null.
    static let nullKey = "a valid configuration with a key given null"
    /// What it counts for a valid configuration holding a key written
    /// after a tag.
    static let taggedKey = "a valid configuration with a tagged key"
    /// What it counts for unknown or repeated keys.
    static let faultyKey = "an unknown or repeated key"
    /// What it counts for a key that isn't plain text.
    static let exoticKey = "a key that isn't plain text"
    /// What it counts for an anchored section and its alias.
    static let aliasedSection = "a section and its alias"
    /// What it counts for text that isn't a configuration.
    static let soupText = "text that isn't a configuration"
    /// What it counts for a configuration written in flow style from the top.
    static let flowFromTop = "flow style from the top"
    /// What it counts for lines ending in `\r\n`.
    static let crlfLines = "lines ending in CRLF"
    /// What it counts for something before the first key.
    static let prefixed = "something before the first key"
    /// The antecedents P11.1 must reach at least once each.
    static let anyAntecedents = [
        validText, oddSpelling, baseSixtyWorkers, otherType, badArguments, faultyKey, exoticKey, aliasedSection,
        soupText, flowFromTop, crlfLines, prefixed, nullArguments, nullOptions, quotedWorkers, zeroLedWorkers,
        emptyDocument, nullKey, taggedKey
    ]

    /// Records an issue naming `subject`, in ASCII, for each law in `laws`
    /// that fails; whether all hold.
    static func holds(_ laws: [(holds: Bool, law: String)], subject: String) -> Bool {
        for law in laws where law.holds == false {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(law.law)")))
        }
        return laws.allSatisfy(\.holds)
    }

    /// The reason of `error` when it is a configuration error naming
    /// `file`; nil for any other error.
    static func reason(of error: any Error) -> String? {
        guard case let .configurationInvalid(path, reason)? = error as? ScanError, path == file else {
            return nil
        }
        return reason
    }

    /// The classes `draft` falls in, for P11.1's tally and the generator's
    /// meta-test.
    static func anyLabels(of draft: ConfigCase) -> [String] {
        var labels: [String] = []
        switch draft.flaw {
        case .aliased:
            labels.append(aliasedSection)

        case .arguments:
            labels.append(badArguments)

        case .exoticKey:
            labels.append(exoticKey)

        case .keyFault:
            labels.append(faultyKey)

        case let .spelling(path, text):
            labels.append(oddSpelling)
            if path == ConfigGen.workersPath, ConfigGen.baseSixtyTraps.contains(text) {
                labels.append(baseSixtyWorkers)
            }

        case .wrongType:
            labels.append(otherType)

        case nil:
            labels.append(draft.soup == nil ? validText : soupText)
        }
        guard draft.soup == nil else {
            return labels
        }
        return labels + [
            (draft.layout.flowDepth == 0, flowFromTop),
            (draft.layout.endsInCRLF, crlfLines),
            (draft.layout.prefix.isEmpty == false, prefixed)
        ]
        .filter(\.0)
        .map(\.1) + (draft.isValid ? validLabels(of: draft) : [])
    }

    /// The classes a valid configuration falls in: empty after a document
    /// start, a collector's `arguments` with no value, swiftmutator's
    /// `options` with no value, a quoted `workers`, one with a leading
    /// zero, a key given null, and a tagged key.
    static func validLabels(of draft: ConfigCase) -> [String] {
        let members = draft.members
        let entries = ConfigGen.argumentTaking.sorted().map { name in
            YAMLDraft.members(at: ["collectors", name], in: members)
        }
        let options = YAMLDraft.members(at: ["collectors", ConfigGen.mutator], in: members)
            .last { $0.key.keyText == "options" }
        let workers = YAMLDraft.members(at: Array(ConfigGen.workersPath.dropLast()), in: members)
            .last { $0.key.keyText == "workers" }?.value
        let isEmptyDocument = members.isEmpty && draft.layout.flowDepth > 0
            && draft.layout.prefix.hasSuffix(ConfigGen.documentStart)
        return [
            (isEmptyDocument, emptyDocument),
            (entries.contains { $0.contains { $0.key.keyText == "arguments" && $0.value == nil } }, nullArguments),
            (options.map { $0.value == nil } == true, nullOptions),
            (workers.map(ConfigGen.quotedWorkers.contains) == true, quotedWorkers),
            (workers.map(ConfigGen.zeroLedWorkers.contains) == true, zeroLedWorkers),
            (draft.nulled.isEmpty == false, nullKey),
            (draft.tagged.isEmpty == false, taggedKey)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Whether `read`, what reading a text gave, is a configuration, or a
    /// configuration error naming `file` for a text that isn't `isValid`.
    /// Records an issue for each law that fails.
    static func checkTotal(isValid: Bool, read: Read) -> Bool {
        checkTotal(isValid: isValid, read: read, unset: nil)
    }

    /// Whether `read`, what reading a text gave, is a configuration, or a
    /// configuration error naming `file` for a text that isn't `isValid`;
    /// and, given `unset`, what reading the text without the keys it gives
    /// null gave, the same configuration. Records an issue for each law
    /// that fails.
    static func checkTotal(isValid: Bool, read: Read, unset: Read?) -> Bool {
        checkTotal(isValid: isValid, read: read, unset: unset, untagged: nil)
    }

    /// Whether `read`, what reading a text gave, is a configuration, or a
    /// configuration error naming `file` for a text that isn't `isValid`;
    /// given `unset`, what reading the text without the keys it gives null
    /// gave, the same configuration; and given `untagged`, what reading
    /// the text with its tagged key written without the tag gave, the same
    /// configuration. Records an issue for each law that fails.
    static func checkTotal(isValid: Bool, read: Read, unset: Read?, untagged: Read?) -> Bool {
        let subject = "reading the text"
        guard case .failure(let error) = read else {
            guard case .success(let configuration) = read else {
                return true
            }
            var laws: [(holds: Bool, law: String)] = []
            if let unset {
                laws.append((
                    (try? unset.get()) == configuration,
                    "reads a key given null as \(configuration), not as the text without it, \(unset)"
                ))
            }
            if let untagged {
                laws.append((
                    (try? untagged.get()) == configuration,
                    "reads a tagged key as \(configuration), not as the text without the tag, \(untagged)"
                ))
            }
            return holds(laws, subject: subject)
        }
        guard let reason = reason(of: error) else {
            return holds([(false, "throws \(error), not a configuration error naming \(file)")], subject: subject)
        }
        return holds([(isValid == false, "refuses a valid configuration: \(reason)")], subject: subject)
    }

    // MARK: P11.1

    /// Invariant: reading any YAML text returns a configuration or throws
    /// a configuration error naming the file, never traps and never throws
    /// another error, and a valid configuration is read, one holding keys
    /// given null as the same text without those keys, and one holding a
    /// key written after a tag as the same text without the tag.
    /// Why it holds: design §4.1.6 (P11.1); `SwiftStatsConfiguration`'s
    /// doc comments (`parse` wraps every YAML error as "not valid YAML",
    /// and every other refusal is `ScanError.configurationInvalid` naming
    /// the path); PRD §10.1 for what a valid configuration holds, that a
    /// key given null reads exactly as if it were missing, and that a key
    /// is read by its text, whatever its tag (U21).
    /// Why it might not: a flawed text may be accepted (an anchored
    /// section aliased under another key the other key takes) or refused,
    /// whichever the reader's rules say; only valid texts must read.
    /// Nesting is at most four levels and texts at most 40 fragments
    /// (assumed: a configuration is small; 3,000 nested sequences read
    /// without trouble, step 14's probe).
    /// Oracle: postconditions, and the generating model for valid texts;
    /// planted defects: Yams' error thrown unwrapped, an error naming
    /// another file, a valid configuration refused (a known key or a valid
    /// spelling forgotten), a key given null read as a value (one of two
    /// such), a tagged key's value ignored, and B30's trap undone, each
    /// detected.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        reading any YAML text returns a configuration or a configuration error naming the file, and a valid one \
        reads, a key given null as if it were missing and a tagged key as if untagged
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func anyTextReads() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.anyRuns), input: ConfigGen.anyCase) { draft in
            PBTTrace.note(draft)
            Self.anyLabels(of: draft).forEach(tally.fire)
            let read = Read { try SwiftStatsConfiguration.parse(draft.text, path: Self.file) }
            let unset = draft.unsetText.map { unsetText in
                Read { try SwiftStatsConfiguration.parse(unsetText, path: Self.file) }
            }
            let untagged = draft.untaggedText.map { untaggedText in
                Read { try SwiftStatsConfiguration.parse(untaggedText, path: Self.file) }
            }
            if Self.checkTotal(isValid: draft.isValid, read: read, unset: unset, untagged: untagged) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.anyAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
