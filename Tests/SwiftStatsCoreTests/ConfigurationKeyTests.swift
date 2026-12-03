import Foundation
@testable import SwiftStatsCore
import Testing

/// Keys and numbers the configuration reader read unlike the rest of the
/// file, found by step 14's probes for P11.1 to P11.3. B31, settled by
/// U21: a key that isn't text (`[a, b]: c`, `? {a: b}`) was dropped where
/// the reader listed keys, so it was accepted; it is now an unknown key
/// at every level the reader reads, the collectors' names too, named in
/// flow style, while an `options` nothing reads yet isn't checked. B32,
/// settled by U21: a tagged key (`!t excluded`) counted as its text when
/// the reader checked keys but wasn't found when it read values, so its
/// value was ignored, and a repeat by text was refused unnamed under
/// `history` and `signals` and not refused under the collectors, a
/// collector or swiftmutator's `options`; keys are now read by their text
/// everywhere, and a repeat by text is refused at every level the reader
/// reads, naming it.
/// B33, settled by U22: swiftmutator's `workers` and `timeout` took only
/// YAML 1.1 numbers, through Yams, so a quoted number was refused there
/// and `010` read as 8, where every other numeric key reads its text,
/// quoted or not; they now read their text with Swift's grammar too.
@Suite("Configuration keys and quoted numbers")
struct ConfigurationKeyTests {
    /// What the reader says of `workers: 3e1`.
    static let workersReason = "`collectors.swiftmutator.options.workers` must be a whole number of at least 1"
    /// What the reader says of `signals.weak-tests.mutants: 3e1`.
    static let mutantsReason = "`signals.weak-tests.mutants` must be a whole number from 1 to 1000000"

    /// What reading `text` gives.
    static func parsed(_ text: String) -> Result<SwiftStatsConfiguration, any Error> {
        Result { try SwiftStatsConfiguration.parse(text, path: "c.yml") }
    }

    @Test(
        "a key that isn't text is refused as an unknown key wherever keys are read, named in flow style (B31, U21)",
        arguments: [
            ("[a, b]: c\n", "unknown key(s): [a, b]"), ("? {a: b}\n: 1\nexcluded: [x]\n", "unknown key(s): {a: b}"),
            ("[a]: 1\nzeta: 2\n", "unknown key(s): [a], zeta"), ("1: x\n", "unknown key(s): 1"),
            ("history:\n  ? [a]\n  : 1\n", "unknown key(s) under `history`: [a]"),
            ("history: {coupling: {[min_support]: 2}}\n", "unknown key(s) under `history.coupling`: [min_support]"),
            ("signals:\n  ? [a]\n  : 1\n", "unknown key(s) under `signals`: [a]"),
            ("signals:\n  hotspot:\n    ? [a]\n    : 1\n", "unknown key(s) under `signals.hotspot`: [a]"),
            ("collectors:\n  swiftlint:\n    ? [a]\n    : 1\n", "unknown key(s): collectors.swiftlint.[a]"),
            ("collectors: {[a]: {}}\n", "unknown key(s): collectors.[a]"),
            (
                "collectors:\n  swiftlint: {}\n  ? {b: c}\n  : ~\n  [a]: 1\n",
                "unknown key(s): collectors.[a], collectors.{b: c}"
            ),
            (
                "collectors: {swiftmutator: {options: {[a]: 1, true: 2}}}\n",
                "unknown key(s): collectors.swiftmutator.options.[a], collectors.swiftmutator.options.true"
            )
        ]
    )
    func nonTextKeys(text: String, reason: String) {
        #expect(throws: ScanError.configurationInvalid("c.yml", reason)) { try Self.parsed(text).get() }
    }

    @Test(
        """
        a key that isn't text in an options no reader reads yet, any collector's but swiftmutator's, is accepted \
        with the options' warning (U21)
        """
    )
    func unreadOptionsNonTextKeys() throws {
        let text = "collectors:\n  swiftlint:\n    options: {[a]: 1}\n  jazzy:\n    options: {? {b: c} : 2}\n"
        let accepted = try Self.parsed(text).get()

        #expect(accepted.unusedKeys == ["collectors.jazzy", "collectors.jazzy.options", "collectors.swiftlint.options"])
        #expect(accepted.collectors["swiftlint"]?.enabled == true)
    }

    @Test(
        """
        a key given twice by its text, once tagged, in an options no reader reads yet is accepted with the \
        options' warning (U21)
        """
    )
    func unreadOptionsRepeats() throws {
        let text = "collectors:\n  swiftlint: {options: {x: 1, !t x: 2}}\n  jazzy: {options: {y: 1, !t y: 2}}\n"
        let accepted = try Self.parsed(text).get()

        #expect(accepted.unusedKeys == ["collectors.jazzy", "collectors.jazzy.options", "collectors.swiftlint.options"])
        #expect(accepted.collectors["swiftlint"]?.enabled == true)
    }

    @Test("a plain 1, true or ~ among the collectors' names is read by its text, a collector not built yet (U21)")
    func scalarCollectorNames() throws {
        let named = try Self.parsed("collectors: {1: {}, true: ~, ~: {enabled: false}}\n").get()

        #expect(named.unusedKeys == ["collectors.1", "collectors.~"])
        #expect(named.collectors.isEmpty)
    }

    @Test("a tagged key is read by its text at every level, its value taken (B32, U21)")
    func taggedKeys() throws {
        let text = """
            !t excluded: [b]
            history: {!!str window: 3d, !t bulk_files: 5, coupling: {!t min_support: 4}}
            signals: {!t hotspot: {!t threshold: 5}, weak-tests: {!t mutants: 6}}
            collectors: {!t swiftlint: {!t enabled: false}, swiftmutator: {!t options: {!t workers: 2}}}

            """
        let tagged = try Self.parsed(text).get()

        #expect(tagged.excluded == ["b"])
        #expect(tagged.history.windowDays == 3)
        #expect(tagged.history.bulkFiles == 5)
        #expect(tagged.history.couplingMinSupport == 4)
        #expect(tagged.signals.percent(for: "hotspot") == 5)
        #expect(tagged.signals.limits["weak-tests"]?["mutants"] == 6)
        #expect(tagged.collectors["swiftlint"]?.enabled == false)
        #expect(tagged.collectors["swiftmutator"]?.workers == 2)
    }

    @Test(
        "a key given twice by its text, once tagged, is refused at every level the reader reads, naming it (B32, U21)",
        arguments: [
            ("excluded: [a]\n!t excluded: [b]\n", "key(s) given more than once: excluded"),
            ("history:\n  window: 3d\n  !t window: 4d\n", "key(s) under `history` given more than once: window"),
            (
                "history: {coupling: {min_support: 2, !t min_support: 3}}\n",
                "key(s) under `history.coupling` given more than once: min_support"
            ),
            ("signals: {hotspot: {}, !t hotspot: {}}\n", "key(s) under `signals` given more than once: hotspot"),
            (
                "signals: {hotspot: {threshold: 5, !t threshold: 6}}\n",
                "key(s) under `signals.hotspot` given more than once: threshold"
            ),
            ("collectors:\n  swiftlint: ~\n  !t swiftlint: {}\n", "key(s) given more than once: collectors.swiftlint"),
            (
                "collectors:\n  swiftlint:\n    enabled: true\n    !t enabled: false\n",
                "key(s) given more than once: collectors.swiftlint.enabled"
            ),
            (
                "collectors: {swiftmutator: {options: {workers: 2, !t workers: 3}}}\n",
                "key(s) given more than once: collectors.swiftmutator.options.workers"
            )
        ]
    )
    func taggedRepeats(text: String, reason: String) {
        #expect(throws: ScanError.configurationInvalid("c.yml", reason)) { try Self.parsed(text).get() }
    }

    @Test(
        "a key given twice with the same text and tag is refused as invalid YAML, naming it, at any level",
        arguments: [
            ("excluded: [a]\n'excluded': [b]\n", "excluded"), ("history: {window: 3d, \"window\": 4d}\n", "window"),
            ("collectors: {swiftlint: {options: {x: 1, x: 2}}}\n", "x")
        ]
    )
    func exactRepeats(text: String, key: String) {
        var reason = ""
        if case .failure(let error) = Self.parsed(text) {
            reason = "\(error)"
        }

        #expect(reason.hasPrefix("c.yml: not valid YAML: "))
        #expect(reason.contains("duplicated key(s): '\(key)'"))
        #expect(reason.contains("given more than once") == false)
    }

    @Test(
        """
        workers and timeout read their text with Swift's grammar, quoted or plain, as other numbers do: a quoted \
        number as the plain one, 010 as 10 (B33, U22)
        """,
        arguments: [
            ("{workers: \"4\", timeout: '30'}", 4, 30.0), ("{workers: 010, timeout: 3e1}", 10, 30),
            ("{workers: +5, timeout: 0x10}", 5, 16), ("{workers: '09', timeout: \"0.25\"}", 9, 0.25)
        ]
    )
    func quotedNumbers(options: String, workers: Int, timeout: Double) throws {
        let configuration = try Self.parsed("collectors:\n  swiftmutator:\n    options: \(options)\n").get()
        let mutator = configuration.collectors["swiftmutator"]
        let others = try Self.parsed("history: {bulk_files: \"30\"}\nsignals: {hotspot: {threshold: '5'}}\n").get()

        #expect(mutator?.workers == workers)
        #expect(mutator?.timeout == timeout)
        #expect(others.history.bulkFiles == 30)
        #expect(others.signals.percent(for: "hotspot") == 5)
    }

    @Test(
        "3e1 is 30 only where a fraction is allowed: a key taking a whole number refuses it (U22)",
        arguments: [
            ("history: {bulk_files: 3e1}\n", "`history.bulk_files` must be a whole number of at least 1"),
            ("collectors: {swiftmutator: {options: {workers: 3e1}}}\n", Self.workersReason),
            ("signals: {weak-tests: {mutants: 3e1}}\n", Self.mutantsReason)
        ]
    )
    func exponentNoWholeNumber(text: String, reason: String) throws {
        let fractions = try Self.parsed("signals: {hotspot: {threshold: 3e1}}\n").get()

        #expect(fractions.signals.percent(for: "hotspot") == 30)
        #expect(throws: ScanError.configurationInvalid("c.yml", reason)) { try Self.parsed(text).get() }
    }
}
