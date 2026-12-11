//
//  FunctionIdentityPBT+Wrapping.swift
//  SwiftStatsCoreTests
//
//  P4.9: wrapping a declaration of a real file in `#if FLAG … #endif`
//  keeps every record's kind and body hash and the record count; each
//  wrapped record's key gains exactly ` #if FLAG`, after the part its own
//  declaration writes and before a file segment or a nested record's
//  ` / `, its parent link follows, and its condition names the flag; no
//  other record changes. Its check, its classes, the property, its
//  examples (a type with accessors, a subscript, an initialiser context
//  and a private nested type; a private function with a nested one; and
//  the conjunction the wrap rules leave out), and a meta-test that feeds
//  planted defects' records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.9: a declaration wrapped in an `#if` clause.
extension FunctionIdentityPBT {
    /// What P4.9's tally counts when a record lies in the wrapped
    /// declaration, the antecedent P4.9 needs: every case, by the wrap
    /// rules (all 1,000 of `DeclarationGenTests`'s).
    static let recordWrapped = "a record wrapped"
    /// What it counts when several records do.
    static let severalWrapped = "several records wrapped"
    /// What it counts when a wrapped record's key holds a file segment, the
    /// antecedent of the condition's place before it: half the draws aim
    /// at it (`WrapGen.fileScopedDraws`), and it fires in 578 of
    /// `DeclarationGenTests`'s 1,000 (design D14: `(1 - 0.578)^100`, about
    /// 3 * 10^-38, is the chance a run of 100 misses it).
    static let fileScopedWrapped = "a file-scoped key wrapped"
    /// What it counts when a wrapped record's key holds a nested record's
    /// ` / `: too rare to require (21 of `DeclarationGenTests`'s 1,000
    /// cases, so a run of 100 misses it with chance about 0.12, and design
    /// D14 would need 651 runs), and no cheap filter finds such declarations
    /// (reading every fixture file's takes about 0.7 s), so it is counted
    /// and printed only; the examples carry it.
    static let nestedWrapped = "a nested key wrapped"

    /// A type with a computed property, a subscript with accessors, a
    /// closure holding a function in a stored property's initialiser, and
    /// a private nested type, beside a function outside it.
    static let wrappedTypeSource = """
        struct Gauge {
            var value: Int {
                get { 1 }
                set { _ = newValue }
            }
            subscript(index: Int) -> Int { get { index } set { _ = newValue } }
            var stored = { () -> Int in
                func inner() -> Int { 2 }
                return inner()
            }()
            private struct Needle { func turn() { func step() {} } }
        }
        func outside() {}

        """

    /// A private function with a nested function, and a type whose member
    /// sits in an `#if` clause.
    static let wrappedConditionsSource = """
        private func helper() -> Int {
            func step() -> Int { 1 }
            return step()
        }
        struct Platform {
            #if os(macOS)
            func mac() {}
            #endif
        }

        """

    /// `key` with ` #if FLAG` added as PRD §6.1 says a record wrapped in
    /// `#if FLAG` gains it: after the part its own declaration writes,
    /// before its first ` / ` or ` @ `.
    static func keyWrapped(_ key: String) -> String {
        let segment = WrapGen.ownSegment(of: key)
        return segment + " #if \(WrapGen.flag)" + key[segment.endIndex...]
    }

    /// Whether `after`, the records of `wrap`'s file with its declaration
    /// wrapped, are `before`, its records, record for record: as many,
    /// with the same kinds and body hashes; each record in the declaration
    /// with its key and its parent's (when the parent is in it too)
    /// wrapped as `keyWrapped(_:)` says and a condition naming the flag;
    /// each other record unchanged, its condition included. Records an
    /// issue for each law that fails.
    static func checkWrap(_ wrap: WrapCase, before: [FunctionRecord], after: [FunctionRecord]) -> Bool {
        let wrappedKeys = Set(WrapGen.wrapped(by: wrap.site, in: before).map(\.key))
        var laws = [(before.count == after.count, "gives \(after.count) records, not \(before.count)")]
        for (old, new) in zip(before, after) {
            guard wrappedKeys.contains(old.key) else {
                laws.append((
                    identity(old) == identity(new) && old.ifConfig == new.ifConfig,
                    "changes \(identity(old)), outside the clause, to \(identity(new))"
                ))
                continue
            }
            let parent = old.parentKey.map { wrappedKeys.contains($0) ? keyWrapped($0) : $0 }
            let expected = "\(keyWrapped(old.key)) | \(old.kind.rawValue) | parent \(parent ?? "-") | \(old.bodyHash)"
            laws.append((identity(new) == expected, "changes \(identity(old)) to \(identity(new)), not \(expected)"))
            laws.append((
                new.ifConfig?.contains(WrapGen.flag) == true,
                "gives \(new.key) the condition \(new.ifConfig ?? "none"), without \(WrapGen.flag)"
            ))
        }
        return holds(laws, subject: "collecting \(wrap.testDescription)")
    }

    /// The classes `wrap`, whose file has `records`, falls in, for P4.9's
    /// tally: the declaration's kind, and whether one or several records,
    /// a file-scoped key or a nested key lie in it.
    static func wrapLabels(of wrap: WrapCase, records: [FunctionRecord]) -> [String] {
        let inside = WrapGen.wrapped(by: wrap.site, in: records)
        let classes = [
            (inside.isEmpty == false, recordWrapped),
            (inside.count > 1, severalWrapped),
            (inside.contains { $0.key.contains(" @ ") }, fileScopedWrapped),
            (inside.contains { $0.key.contains(" / ") }, nestedWrapped)
        ]
        return (["wrapped: \(wrap.site.kind)"] + classes.filter(\.0).map(\.1)).sorted()
    }

    /// The case wrapping the declaration of kind `kind` that starts on
    /// line `line` of `source`, a file at the default path.
    static func wrapCase(_ kind: String, onLine line: Int, in source: String) throws -> (WrapCase, CorpusSource) {
        let file = try corpusSource(source)
        let sites = WrapGen.sites(in: file)
        let pick = try #require(sites.firstIndex { $0.kind == kind && $0.span.start.line == line })
        return (try #require(WrapCase(source: file, fileIndex: 0, pick: pick)), file)
    }

    /// The records of `source` and of `edited`, its bytes after an edit,
    /// collected as the structural properties' bodies collect them.
    static func records(
        of source: CorpusSource,
        edited: [UInt8]
    ) throws -> (before: [FunctionRecord], after: [FunctionRecord]) {
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let changed = try #require(ParsedFileHarness.decoded(Data(edited)))
        return (
            FunctionCollector.collect(original.tree, context: context(of: original)),
            FunctionCollector.collect(changed.tree, context: context(of: changed))
        )
    }

    // MARK: P4.9

    /// Invariant: wrapping a declaration of a fixture file in `#if FLAG …
    /// #endif` keeps the record count and every record's kind and body
    /// hash; each record in the declaration gains exactly ` #if FLAG` in
    /// its key, after the part its own declaration writes, its parent
    /// link follows, and its condition names the flag; every other record
    /// is unchanged.
    /// Why it holds: PRD §6.1 (the key holds the `#if` condition; the file
    /// path comes after it, for file-scoped declarations; a nested
    /// record's key starts with its parent's) and §6.6 (the body hash is
    /// the body's tokens, and the clause's tokens are outside every body).
    /// Why it might not: the wrap rules (assumed bounds) leave out a
    /// declaration already under an `#if` or holding one around a
    /// record's own declaration, whose conditions join with `&&` (pinned
    /// below), and one sharing its key's own part with a record outside
    /// it; only declarations at file scope and among members are wrapped,
    /// never one inside a body, whose hash would hold the clause.
    /// Oracle: metamorphic, the keys wrapped by `keyWrapped(_:)`; planted
    /// defects: the condition left out of keys (detected in calibration
    /// and by the meta-test), the file segment written before the
    /// condition (detected in calibration), the condition put at the
    /// key's end (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "wrapping a declaration in #if FLAG keeps every count, body hash and parent; its keys gain exactly the flag",
        .timeLimit(PBTBudget.timeLimit)
    )
    func wrappingAddsTheCondition() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: WrapGen.cases(in: corpus)) { wrap in
            PBTTrace.note(wrap)
            let source = corpus[wrap.fileIndex]
            guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                  let edited = ParsedFileHarness.decoded(Data(wrap.edited), path: source.path) else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(wrap.path)")
                return
            }
            let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
            let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
            Self.wrapLabels(of: wrap, records: before).forEach(tally.fire)
            if Self.checkWrap(wrap, before: before, after: after) == false {
                PBTTrace.firstFailure(wrap, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.recordWrapped, Self.fileScopedWrapped], unlessFailed: latch, sourceLocation: #_sourceLocation
        )
    }

    @Test("a type wrapped in #if gives each member's key the flag before any nested part or file segment")
    func wrappedTypeKeys() throws {
        let (wrap, source) = try Self.wrapCase("struct", onLine: 1, in: Self.wrappedTypeSource)
        let (before, after) = try Self.records(of: source, edited: wrap.edited)
        let file = ParsedFileHarness.defaultPath

        #expect(Self.checkWrap(wrap, before: before, after: after))
        #expect(after.map(\.key) == [
            "Lib::Gauge::var value: Int { get } #if PBT_WRAPPED",
            "Lib::Gauge::var value: Int { set } #if PBT_WRAPPED",
            "Lib::Gauge::subscript(_: Int) -> Int #if PBT_WRAPPED",
            "Lib::Gauge::subscript(_: Int) -> Int #if PBT_WRAPPED / { get }",
            "Lib::Gauge::subscript(_: Int) -> Int #if PBT_WRAPPED / { set }",
            "Lib::Gauge::var stored = <initializer> #if PBT_WRAPPED / func inner() -> Int",
            "Lib::Gauge.Needle::func turn() #if PBT_WRAPPED @ \(file)",
            "Lib::Gauge.Needle::func turn() #if PBT_WRAPPED @ \(file) / func step()",
            "Lib::func outside()"
        ])
        #expect(after.map(\.ifConfig) == Array(repeating: "PBT_WRAPPED", count: 8) + [nil])
    }

    @Test("a private function wrapped in #if gives its key the flag before the file segment, its nested key too")
    func wrappedPrivateKeys() throws {
        let (wrap, source) = try Self.wrapCase("func", onLine: 1, in: Self.wrappedConditionsSource)
        let (before, after) = try Self.records(of: source, edited: wrap.edited)
        let file = ParsedFileHarness.defaultPath

        #expect(Self.checkWrap(wrap, before: before, after: after))
        #expect(after.prefix(2).map(\.key) == [
            "Lib::func helper() -> Int #if PBT_WRAPPED @ \(file)",
            "Lib::func helper() -> Int #if PBT_WRAPPED @ \(file) / func step() -> Int"
        ])
        #expect(after[1].parentKey == after[0].key)
    }

    @Test("the wrap rules leave out a type holding an #if around a member, whose conditions the collector joins")
    func wrappedConditionsJoin() throws {
        let file = try Self.corpusSource(Self.wrappedConditionsSource)
        let sites = WrapGen.sites(in: file)
        let platform = try #require(WrapGen.candidates(in: file).first { $0.kind == "struct" })
        let edited = WrapGen.edited(file, at: platform)
        let (_, after) = try Self.records(of: file, edited: edited)

        #expect(sites.map(\.kind) == ["func"])
        #expect(after.last?.key == "Lib::Platform::func mac() #if PBT_WRAPPED && os(macOS)")
    }

    @Test("a planted defect's records fail P4.9's law")
    func wrapDefectsDetected() throws {
        let (wrap, source) = try Self.wrapCase("struct", onLine: 1, in: Self.wrappedTypeSource)
        let (before, after) = try Self.records(of: source, edited: wrap.edited)
        let unwrapped = zip(before, after).map { old, new in new.replacingKeys(key: old.key, parentKey: old.parentKey) }
        let trailing = zip(before, after).map { old, new in
            let key = old.key + " #if \(WrapGen.flag)"
            return new.ifConfig == nil ? new : new.replacingKeys(key: key, parentKey: new.parentKey)
        }

        #expect(Self.checkWrap(wrap, before: before, after: after))
        PlantedDefect.expectDetected("the condition left out of keys", sourceLocation: #_sourceLocation) {
            Self.checkWrap(wrap, before: before, after: unwrapped)
        }
        PlantedDefect.expectDetected("the condition put at the key's end", sourceLocation: #_sourceLocation) {
            Self.checkWrap(wrap, before: before, after: trailing)
        }
    }
}
