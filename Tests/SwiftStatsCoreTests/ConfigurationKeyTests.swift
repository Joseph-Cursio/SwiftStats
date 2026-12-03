import Foundation
@testable import SwiftStatsCore
import Testing

/// Keys and numbers the configuration reader read unlike the rest of the
/// file, found by step 14's probes for P11.1 to P11.3. B31, settled by
/// U21: a key that isn't text (`[a, b]: c`, `? {a: b}`) was dropped where
/// the reader listed keys, so it was accepted; it is now an unknown key
/// at every level the reader reads, the collectors' names too, named in
/// flow style, while an `options` nothing reads yet isn't checked. Still
/// pinned as known issues (design D17): B32, a tagged key (`!t excluded`)
/// counts as its text when the reader checks keys but isn't found when it
/// reads values, so its value is ignored, and a repeat by text is refused
/// unnamed under `history` and `signals` and not refused under a
/// collector or swiftmutator's `options`; the expectations are U21's
/// reading, keys read by their text everywhere. B33: swiftmutator's
/// `workers` and `timeout` take only YAML numbers, through Yams, so a
/// quoted number is refused there, where every other numeric key reads
/// its text, quoted or not; the expectation is U22's reading, a quoted
/// number read as the plain one.
@Suite("Configuration keys and quoted numbers")
struct ConfigurationKeyTests {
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

    @Test("a plain 1, true or ~ among the collectors' names is read by its text, a collector not built yet (U21)")
    func scalarCollectorNames() throws {
        let named = try Self.parsed("collectors: {1: {}, true: ~, ~: {enabled: false}}\n").get()

        #expect(named.unusedKeys == ["collectors.1", "collectors.~"])
        #expect(named.collectors.isEmpty)
    }

    @Test("a tagged key is read by its text: its value taken, a repeat by text refused naming it (B32, awaiting U21)")
    func taggedKeys() throws {
        let tagged = try Self.parsed("!t excluded: [b]\n").get()
        let collectorRepeat = Self.parsed("collectors:\n  swiftlint:\n    enabled: true\n    !t enabled: false\n")
        let historyRepeat = Self.parsed("history:\n  window: 3d\n  !t window: 4d\n")

        withKnownIssue("B32: awaiting U21") {
            #expect(tagged.excluded == ["b"])
            #expect(throws: ScanError.self) { try collectorRepeat.get() }
            #expect("\(historyRepeat)".contains("window"))
        }
        #expect(throws: ScanError.self) { try historyRepeat.get() }
        #expect(throws: ScanError.self) { try Self.parsed("excluded: [a]\n!t excluded: [b]\n").get() }
    }

    @Test("a quoted number reads as the plain one for workers and timeout, as for other numbers (B33, awaiting U22)")
    func quotedNumbers() throws {
        let options = Self.parsed("collectors:\n  swiftmutator:\n    options: {workers: \"4\", timeout: '30'}\n")
        let others = try Self.parsed("history: {bulk_files: \"30\"}\nsignals: {hotspot: {threshold: '5'}}\n").get()

        withKnownIssue("B33: awaiting U22") {
            let mutator = try options.get().collectors["swiftmutator"]
            #expect(mutator?.workers == 4)
            #expect(mutator?.timeout == 30)
        }
        #expect(others.history.bulkFiles == 30)
        #expect(others.signals.percent(for: "hotspot") == 5)
    }
}
