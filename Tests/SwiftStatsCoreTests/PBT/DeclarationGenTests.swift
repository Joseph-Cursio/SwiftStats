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
    /// The wrap cases `wrapClasses` draws: fewer than design D14's thousand,
    /// which took 12.2 s serially (load average 4.5 to 3.4), since a wrap case
    /// parses the original four times and the wrapped copy once and collects
    /// records twice. Run alone, which pays the fixture corpus's one-time load
    /// (about 0.25 s), forty-five take 0.878 s and fifty 0.929 s (medians of
    /// seven and two runs, load average 2.3 to 3.9), so this is the largest
    /// multiple of five whose median is within 0.9 s, which leaves a tenth of a
    /// generator meta-test's 1 s for load and noise. The sixty drawn before the
    /// hardening PR took 1.029 s alone (two runs, load average 2.2 to 2.6).
    static let wrapDraws = 45
    /// The target cases `targetClasses` draws: fewer than design D14's
    /// thousand, which took 6.8 s serially (load average 4.5 to 3.4), since a
    /// target case parses and collects up to sixteen files. Run alone, which
    /// pays the fixture corpus's one-time load (about 0.25 s), eighty take
    /// 0.854 s and eighty-five 0.902 s (medians of five and nine runs,
    /// load average 2.2 to 5.9), so this is the largest multiple of five whose
    /// median is within 0.9 s, which leaves a tenth of a generator meta-test's
    /// 1 s for load and noise.
    static let targetDraws = 80
    /// The append cases `appendClasses` draws: fewer than design D14's
    /// thousand, which took 7.8 s serially (load average 4.5 to 3.4), since an
    /// append case parses the original three times and the appended copy once
    /// and collects records once. Run alone, which pays the fixture corpus's
    /// one-time load (about 0.25 s), seventy-five take 0.893 s and eighty
    /// 0.936 s (medians of seven and two runs, load average 3.4 to 5.9), so
    /// this is the largest multiple of five whose median is within 0.9 s, which
    /// leaves a tenth of a generator meta-test's 1 s for load and noise.
    static let appendDraws = 75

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

        #expect(targets.count == 53)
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

    /// About half the cases wrap a file-scoped key, since half the draws
    /// take one of the six declarations `WrapGen.fileScopedSites(in:)`
    /// lists; none wraps a nested key, a class P4.9's examples carry.
    @Test("forty-five wrap cases reach each class of P4.9 an exact number of times")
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
            "a file-scoped key wrapped": 30,
            "a record wrapped": 45,
            "several records wrapped": 5,
            "wrapped: actor": 4,
            "wrapped: extension": 6,
            "wrapped: func": 34,
            "wrapped: struct": 1
        ])
    }

    @Test("eighty target cases reach each class of P4.10 an exact number of times")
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
            "a file copied": 37,
            "a target of several files": 61,
            "files collected out of path order": 43,
            "keys collided": 24,
            "out of path order with keys colliding": 19
        ])
    }

    @Test("seventy-five append cases reach each class of P4.11 an exact number of times")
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
            "appended at the file's end": 24,
            "appended to a type's members": 51,
            "other records kept": 66,
            "other records moved": 28
        ])
    }
}
