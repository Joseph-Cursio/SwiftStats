import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the declaration-level identity properties draw (design §3, D14):
/// the declarations the wrap rules allow and what wrapping does to the
/// bytes; the fixture targets and the order a case collects them in; the
/// places a function is appended at and its name; and, from a fixed seed,
/// how often P4.9's wraps, P4.10's targets and P4.11's appended functions
/// reach each class. The counts hold under this engine's generator code,
/// this standard library, these fixtures and this collector; a change to
/// any of them, or to a list or range in `WrapGen`, `TargetOrderGen` or
/// `AppendGen`, redraws them.
@Suite("Declaration edit generators")
struct DeclarationGenTests {
    /// The wrap cases `wrapClasses` draws: design D14's thousand. A wrap case
    /// parses the original four times and the wrapped copy once and collects
    /// records twice, so the thousand take 12.5 s run alone, serially, the
    /// fixture corpus's one-time load (about 0.25 s) included (median of
    /// three runs, 12.5 to 13.3 s, load average 5.3 to 7.8): the slowest
    /// generator meta-test, within the 16 s that leaves a fifth of a
    /// generator meta-test's 20 s limit for load and noise.
    static let wrapDraws = 1_000
    /// The target cases `targetClasses` draws: design D14's thousand. A
    /// target case parses and collects up to sixteen files, so the thousand
    /// take 7.2 s run alone, serially, the fixture corpus's load included
    /// (median of three runs, 7.2 to 7.4 s, load average 5.3 to 7.8),
    /// within the 16 s that leaves a fifth of a generator meta-test's 20 s
    /// limit for load and noise.
    static let targetDraws = 1_000
    /// The append cases `appendClasses` draws: design D14's thousand. An
    /// append case parses the original three times and the appended copy
    /// once and collects records once, so the thousand take 8.2 s run alone,
    /// serially, the fixture corpus's load included (median of three runs,
    /// 8.1 to 8.2 s, load average 5.3 to 7.8), within the 16 s that leaves
    /// a fifth of a generator meta-test's 20 s limit for load and noise.
    static let appendDraws = 1_000

    /// A file with a declaration of each place the wrap rules name.
    static let wrapPlacesSource = """
        import Foundation
        #if DEBUG
        func debugOnly() {}
        #endif
        enum Mode { case fast, slow }
        extension Mode {
            var label: String { "mode" }
            func describe() -> String { label }
        }
        func run() {
            struct Local { func inner() {} }
        }

        """

    @Test("the wrap rules keep declarations holding a record outside every body and #if, and refuse the rest")
    func wrapPlaces() throws {
        let source = try #require(CorpusSource(path: "Wrap.swift", text: Self.wrapPlacesSource, byteOrderMark: false))
        let candidates = WrapGen.candidates(in: source)
        let sites = WrapGen.sites(in: source)

        #expect(candidates.map(\.kind) == ["other", "other", "enum", "other", "extension", "var", "func", "func"])
        #expect(sites.map(\.kind) == ["extension", "var", "func", "func"])
        #expect(sites.map(\.span.start.line) == [6, 7, 8, 10])
        #expect(sites.allSatisfy { WrapCase(source: source, fileIndex: 0, pick: sites.firstIndex(of: $0) ?? 0) != nil })
    }

    @Test("the file-scoped sites are the allowed declarations holding a private record, in files naming private")
    func fileScopedSites() throws {
        let open = try #require(CorpusSource(path: "Open.swift", text: Self.wrapPlacesSource, byteOrderMark: false))
        let text = "struct Shelf {\n    private func dust() {}\n    func stack() {}\n}\nprivate func sweep() {}\n"
        let closed = try #require(CorpusSource(path: "Closed.swift", text: text, byteOrderMark: false))
        let scoped = WrapGen.fileScopedSites(in: [open, closed])

        #expect(WrapGen.sites(in: closed).map(\.span.start.line) == [1, 2, 3, 5])
        #expect(scoped.map(\.file) == [1, 1, 1])
        #expect(scoped.map(\.site) == [0, 1, 3])
        #expect(WrapGen.fileScopedSites(in: SourceCorpus.fixtures).count == 6)
    }

    @Test("wrapping puts the clause on lines of its own around the declaration's text")
    func wrapEdits() throws {
        let source = try #require(CorpusSource(path: "Wrap.swift", text: Self.wrapPlacesSource, byteOrderMark: true))
        let site = try #require(WrapGen.sites(in: source).last)
        let edited = WrapGen.edited(source, at: site)
        let text = try #require(String(bytes: edited, encoding: .utf8))

        #expect(text.contains("\n#if PBT_WRAPPED\nfunc run() {\n    struct Local { func inner() {} }\n}\n#endif\n\n"))
        #expect(edited.count == source.bytes.count + WrapGen.opening.utf8.count + WrapGen.closing.utf8.count)
        #expect(WrapGen.addsOnlyTheClause(edited, at: site, in: source))
        #expect(WrapGen.ownSegment(of: "Lib::T::func f() @ A.swift / func g()") == "Lib::T::func f()")
    }

    @Test("the fixture targets group files by their target folder, a manifest alone, test targets marked")
    func fixtureTargets() {
        let targets = FunctionIdentityPBT.fixtureTargets
        let largest = targets.max { $0.files.count < $1.files.count }

        #expect(targets.count == 61)
        #expect(targets.map(\.files.count).reduce(0, +) == SourceCorpus.fixtures.count)
        #expect(largest?.name == "Index/Sources/IndexCore" && largest?.files.count == TargetOrderGen.keyCount - 1)
        #expect(targets.first { $0.name == "Index/Package.swift" }?.files.count == 1)
        #expect(targets.filter(\.isTestTarget).allSatisfy { $0.name.contains("/Tests/") })
    }

    @Test("a target case orders its files by key, ties by index, and names its copy after the original")
    func targetOrder() throws {
        let target = try #require(FunctionIdentityPBT.fixtureTargets.first { $0.files.count == 3 })
        let copied = TargetCase(target: target, targetIndex: 0, copies: true, copy: 4, keys: [5, 1, 5, 0])
        let plain = TargetCase(target: target, targetIndex: 0, copies: false, copy: 4, keys: [0, 0, 0])

        #expect(copied.order == [3, 1, 0, 2])
        #expect(copied.copied == 1)
        #expect(copied.files.last?.path == String(target.files[1].path.dropLast(".swift".count)) + "+Copy.swift")
        #expect(copied.files.last?.bytes == target.files[1].bytes)
        #expect(plain.order == [0, 1, 2] && plain.copied == nil)
    }

    @Test("functions append at each type's closing brace and the file's end, under a name the file doesn't hold")
    func appendPlaces() throws {
        let text = "struct A { func pbtAppended0() {} }\nextension A {\n}\n"
        let source = try #require(CorpusSource(path: "Append.swift", text: text, byteOrderMark: false))
        let sites = AppendGen.sites(in: source)

        #expect(sites.map(\.place) == [.members, .members, .fileEnd])
        #expect(sites.map(\.position) == [
            SourcePosition(line: 1, column: 35), SourcePosition(line: 3, column: 1), SourcePosition(line: 4, column: 1)
        ])
        #expect(AppendGen.name(in: source) == "pbtAppended1")
        #expect([0, 1].allSatisfy { AppendCase(source: source, fileIndex: 0, inMembers: true, pick: $0) != nil })
        #expect(AppendCase(source: source, fileIndex: 0, inMembers: false, pick: 0)?.site.place == .fileEnd)
    }

    /// More than half the cases wrap a file-scoped key, since half the draws
    /// take one of the six declarations `WrapGen.fileScopedSites(in:)`
    /// lists; 21 wrap a nested key, too few for P4.9 to require, so its
    /// examples carry that class.
    @Test("a thousand wrap cases reach each class of P4.9 an exact number of times")
    func wrapClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = WrapGen.cases(in: corpus)
        for _ in 0..<Self.wrapDraws {
            let wrap = try generator.run(using: &random, limit: IdentityGenTests.attempts)
            let records = IdentityGenTests.records(of: corpus[wrap.fileIndex])
            for label in FunctionIdentityPBT.wrapLabels(of: wrap, records: records) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a file-scoped key wrapped": 572,
            "a nested key wrapped": 17,
            "a record wrapped": 1_000,
            "several records wrapped": 139,
            "wrapped: actor": 105,
            "wrapped: class": 10,
            "wrapped: deinit": 2,
            "wrapped: enum": 3,
            "wrapped: extension": 102,
            "wrapped: func": 692,
            "wrapped: init": 21,
            "wrapped: struct": 50,
            "wrapped: subscript": 3,
            "wrapped: var": 12
        ])
    }

    @Test("a thousand target cases reach each class of P4.10 an exact number of times")
    func targetClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let generator = TargetOrderGen.cases(in: FunctionIdentityPBT.fixtureTargets)
        for _ in 0..<Self.targetDraws {
            let target = try generator.run(using: &random, limit: 1)
            let files = target.files.compactMap { ParsedFileHarness.decoded($0.data, path: $0.path) }
            let resolved = FunctionIdentityPBT.resolvedTarget(files, isTestTarget: target.isTestTarget)
            for label in FunctionIdentityPBT.orderLabels(of: target, warnings: resolved.warnings) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a file copied": 502,
            "a target of several files": 711,
            "files collected out of path order": 509,
            "keys collided": 386,
            "out of path order with keys colliding": 292
        ])
    }

    @Test("a thousand append cases reach each class of P4.11 an exact number of times")
    func appendClasses() throws {
        var random = IdentityGenTests.seeded
        var counts: [String: Int] = [:]
        let corpus = SourceCorpus.fixtures
        let generator = AppendGen.cases(in: corpus)
        for _ in 0..<Self.appendDraws {
            let append = try generator.run(using: &random, limit: IdentityGenTests.attempts)
            let records = IdentityGenTests.records(of: corpus[append.fileIndex])
            for label in FunctionIdentityPBT.appendLabels(of: append, records: records) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "appended at the file's end": 252,
            "appended to a type's members": 748,
            "other records kept": 870,
            "other records moved": 332
        ])
    }
}
