@testable import SwiftStatsCore
import Testing

/// What counts as a property test's own (PRD §7.11, issue 58): the functions
/// held by the properties it reads, and the helpers of its own file or type.
@Suite("Property test pieces")
struct PropertyTestPieceTests {
    @Test("""
        a test checks the functions a table it reads holds, as closures or by name, stored or computed; not what \
        builds the table's other values, nor another type's or file's table of the same name
        """)
    func tables() throws {
        let suite = """
            struct TableTests {
                private static let implementations = [("a", { BuildRows.normal($0) }), ("b", CacheRows.normal)]
                private static var computed: [(BuildRows) -> Int] { [{ $0.report() }] }
                private static let inputs = [BuildRows.normal("x")]
                static let open = [BuildRows.normal]
                \(MatcherPackage.property("compares", "for item in Self.implementations { _ = item.1(\"a\") }"))
                \(MatcherPackage.property("computes", "for report in Self.computed { _ = report(BuildRows()) }"))
                \(MatcherPackage.property("feeds", "_ = Self.inputs"))
            }
            let shared = [CacheRows.normal]
            private let own = [CacheRows.normal]
            """
        let other = """
            struct OtherTests {
                static let open = [{ (value: Int) in value }]
                \(MatcherPackage.property("comparesOther", "_ = Self.open"))
                \(MatcherPackage.property("comparesNamed", "_ = TableTests.open"))
                \(MatcherPackage.property("comparesHidden", "_ = TableTests.computed"))
                \(MatcherPackage.property("comparesShared", "for each in shared { _ = each(\"a\") }"))
                \(MatcherPackage.property("comparesPrivate", "_ = own"))
            }
            """
        #expect(try MatcherPackage.checked(["TableTests.swift": suite, "OtherTests.swift": other]) == [
            "compares": ["BuildRows.normal", "CacheRows.normal"],
            "computes": ["BuildRows.report"],
            "comparesNamed": ["BuildRows.normal", "BuildRows.normalKeeping"],
            "comparesShared": ["CacheRows.normal"]
        ])
    }

    @Test("a helper of the test's own file or type counts for it, and one it shares with other suites doesn't")
    func helpers() throws {
        let suite = """
            private func build() -> BuildRows { BuildRows() }
            private let all = [BuildRows.normal]
            private func agree(_ text: String) -> Bool { all.allSatisfy { $0(text) == text } }
            struct HelperTests {
                \(MatcherPackage.property("throughFile", "#expect(build().report() == value)"))
                \(MatcherPackage.property("throughHelpersTable", "#expect(agree(\"a\"))"))
                \(MatcherPackage.property("throughType", "#expect(roundTrip(Entry()) == nil)"))
                \(MatcherPackage.property("throughShared", "#expect(prepared() == value)"))
            }
            """
        let extended = """
            extension HelperTests {
                func roundTrip<Value: Codable>(_ value: Value) -> Value? {
                    try? JSONDecoder().decode(Value.self, from: JSONEncoder().encode(value))
                }
            }
            """
        #expect(try MatcherPackage.checked([
            "HelperTests.swift": suite,
            "HelperTests+Coding.swift": extended,
            "Support.swift": "func prepared() -> Int { CacheRows().report() }"
        ]) == [
            "throughFile": ["BuildRows.report"],
            "throughHelpersTable": ["BuildRows.normal", "BuildRows.normalKeeping"],
            "throughType": ["Entry.encode"]
        ])
    }

    @Test("""
        a partner given only by name is the one function of the module with its name and labels, and none when \
        there are several
        """)
    func partners() throws {
        let tests = MatcherPackage.property("folds", "#expect(fold([value]) == 0)")
            + MatcherPackage.property("reports", "#expect(BuildRows().report() == value)")
            + MatcherPackage.property("unfolds", "#expect(unfold(value).isEmpty)")
        let measured = try MatcherPackage.measured(["RowTests.swift": tests])
        let total = try #require(measured.records["Lib::BuildRows::var total: Int { get }"])
        let count = { (partner: String) in
            measured.links.linked(.suggestion(on: total, partner: partner)).testKeys.count
        }

        #expect(count("fold(_:)") == 1)
        #expect(count("fold") == 1)
        #expect(count("fold(by:)") == 0)
        #expect(count("report()") == 0)
        #expect(count("unfold(_:)") == 0)
    }

    @Test("a property names the types of the values a test takes from it, by its annotation or what it builds")
    func valueTypes() throws {
        let suite = """
            struct ValueTests {
                let subject = BuildRows()
                static let rows: Generator<CacheRows> = Gen.int().map { _ in .init() }
                \(MatcherPackage.property("stored", "_ = subject.report()"))
                \(MatcherPackage.property("drawn", "for row in Self.rows { _ = row.report() }"))
            }
            #if canImport(Foundation)
            private let table = [BuildRows.scaled]
            #endif
            \(MatcherPackage.property("conditional", "_ = table"))
            \(MatcherPackage.property("hides", "let table = [value]; _ = table"))
            """
        #expect(try MatcherPackage.checked(["ValueTests.swift": suite]) == [
            "stored": ["BuildRows.report"],
            "drawn": ["CacheRows.report"],
            "conditional": ["BuildRows.scaled"]
        ])
    }

    @Test("""
        a property hidden by a local of the test still names the type of what the test takes from it, when its own \
        file or type declares it, and holds nothing
        """)
    func hiddenProperties() throws {
        let suite = """
            private let row = Gen.int().map { _ in BuildRows() }
            private let run = [BuildRows.normal]
            struct HiddenTests {
                let subject = CacheRows()
                \(MatcherPackage.property("drawn", "check(input: row) { row in _ = row.report() }"))
                \(MatcherPackage.property("rebound", "let subject = subject; _ = subject.report()"))
                \(MatcherPackage.property("held", "for run in [value] { _ = run }"))
                \(MatcherPackage.property("elsewhere", "for line in [value] { _ = line.report() }"))
                \(MatcherPackage.property("throughHelper", "_ = Self.isSound()"))
                private static func isSound() -> Bool { let row = row; return row.report() == 1 }
            }
            """
        #expect(try MatcherPackage.checked([
            "HiddenTests.swift": suite,
            "Support.swift": """
                let line = CacheRows()
                struct Other { let line = CacheRows() }
                extension HiddenTests { private static let line = CacheRows() }
                """
        ]) == [
            "drawn": ["BuildRows.report"],
            "rebound": ["CacheRows.report"],
            "throughHelper": ["BuildRows.report"]
        ])
    }

    @Test("a table's closures lead to the helpers they call, and suites of the same name in other types share nothing")
    func tablesAndNamesakes() throws {
        let laws = { (space: String, type: String) in
            """
            enum \(space) {
                struct Laws {
                    static let table = [{ (text: String) in agree(text) }]
                    static let direct = [\(type).normal]
                    static func agree(_ text: String) -> Bool { \(type).normal(text) == text }
                    \(MatcherPackage.property(space.lowercased() + "Table", "_ = Self.table"))
                    \(MatcherPackage.property(space.lowercased() + "Direct", "_ = Self.direct"))
                    \(MatcherPackage.property(space.lowercased() + "Helper", "_ = Self.agree(\"a\")"))
                }
            }
            """
        }
        let extended = """
            extension Alpha.Laws {
                \(MatcherPackage.property("alphaExtended", "_ = Self.agree(\"a\")"))
            }
            """
        #expect(try MatcherPackage.checked([
            "AlphaTests.swift": laws("Alpha", "BuildRows"),
            "AlphaTests+More.swift": extended,
            "BetaTests.swift": laws("Beta", "CacheRows")
        ]) == [
            "alphaTable": ["BuildRows.normal"],
            "alphaDirect": ["BuildRows.normal", "BuildRows.normalKeeping"],
            "alphaHelper": ["BuildRows.normal"],
            "alphaExtended": ["BuildRows.normal"],
            "betaTable": ["CacheRows.normal"],
            "betaDirect": ["CacheRows.normal"],
            "betaHelper": ["CacheRows.normal"]
        ])
    }

    @Test("""
        a helper's or a property's names mean what they do where it is written: its own members and file, and in an \
        extension of the library's type, that type
        """)
    func scopes() throws {
        let suite = """
            private enum Samples { static let functions = [BuildRows.normal] }
            private enum Checks {
                static let table = [BuildRows.scaled]
                static func run() { verify(); _ = Self.table }
                static func verify() {}
            }
            extension CacheRows {
                static func isStable(_ text: String) -> Bool { normal(text) == Self.normal(text) }
                static func all(_ texts: [String]) -> [String] { texts.map(Self.normal) }
            }
            struct ScopeTests {
                static let table = [CacheRows.report]
                func verify() { _ = BuildRows().total }
                \(MatcherPackage.property("ownSamples", "_ = Samples.functions"))
                \(MatcherPackage.property("throughChecks", "Checks.run()"))
                \(MatcherPackage.property("throughExtension", "_ = CacheRows.isStable(\"a\")"))
                \(MatcherPackage.property("throughNamed", "_ = CacheRows.all([\"a\"])"))
                static let made = ScopeTests(run: BuildRows.scaled)
                let run = { (text: String) in BuildRows.normal(text) }
                \(MatcherPackage.property("implicitly", "let suite: ScopeTests = .made; _ = suite"))
                \(MatcherPackage.property("onSelf", "_ = self.run(\"a\")"))
            }
            """
        let other = """
            private enum Samples { static let functions = [CacheRows.normal] }
            \(MatcherPackage.property("otherSamples", "_ = Samples.functions"))
            """
        #expect(try MatcherPackage.checked(["ScopeTests.swift": suite, "OtherTests.swift": other]) == [
            "ownSamples": ["BuildRows.normal", "BuildRows.normalKeeping"],
            "throughChecks": ["BuildRows.scaled"],
            "throughExtension": ["CacheRows.normal"],
            "throughNamed": ["CacheRows.normal"],
            "implicitly": ["BuildRows.scaled"],
            "onSelf": ["BuildRows.normal"],
            "otherSamples": ["CacheRows.normal"]
        ])
    }
}
