@testable import SwiftStatsCore
import Testing

/// Which functions a property test checks by what it writes itself (PRD
/// §7.11, issue 58): the call's receiver, labels and type.
@Suite("Property test matcher")
struct PropertyTestMatcherTests {
    @Test("""
        a member's call counts for the type the test names, with fitting labels: a static method's on that type \
        alone, an instance method's on any value
        """)
    func members() throws {
        let tests = [
            MatcherPackage.property("tallies", "#expect(tally.report() == value)"),
            MatcherPackage.property("reports", "#expect(BuildRows().report() == value)"),
            MatcherPackage.property("reportsNamed", "let rows = CacheRows(); #expect(rows.report() == value)"),
            MatcherPackage.property("normal", "_ = CacheRows(); #expect(BuildRows.normal(\"a\") == \"a\")"),
            MatcherPackage.property("normalOnValue", "_ = BuildRows(); #expect(tally.normal(\"a\") == \"a\")"),
            MatcherPackage.property("normalOnResult", "_ = BuildRows(); _ = make(value).normal(\"a\")"),
            MatcherPackage.property("normalImplicitly", "let text = BuildRows() == .normal(\"a\")"),
            MatcherPackage.property("instanceOnType", "_ = BuildRows(); #expect(Tally.report() == value)"),
            MatcherPackage.property("reportsAll", "#expect(BuildRows.report() == value)"),
            MatcherPackage.property("ownReport", "_ = BuildRows(); #expect(report() == value)"),
            MatcherPackage.property("normalElsewhere", "_ = BuildRows(); _ = Paper.BuildRows.normal(\"a\")"),
            MatcherPackage.property("mislabelled", "_ = BuildRows().scaled(to: value)"),
            MatcherPackage.property("scales", "_ = BuildRows().scaled(by: value)"),
            MatcherPackage.property("hides", "_ = BuildRows().hidden()"),
            MatcherPackage.property("reads", "#expect(BuildRows().total == value)")
        ]
        #expect(try MatcherPackage.checked(["RowTests.swift": tests.joined()]) == [
            "reports": ["BuildRows.report"],
            "reportsNamed": ["CacheRows.report"],
            "reportsAll": ["BuildRows.reportAll"],
            "normal": ["BuildRows.normal"],
            "normalImplicitly": ["BuildRows.normal"],
            "scales": ["BuildRows.scaled"],
            "reads": ["BuildRows.total"]
        ])
    }

    @Test("a typealias names its type, and a file named for a type stands for naming it")
    func naming() throws {
        let aliased = "private typealias Rows = BuildRows\n"
            + MatcherPackage.property("aliased", "_ = Rows.normal(\"a\")")
        #expect(try MatcherPackage.checked([
            "AliasTests.swift": aliased,
            "CacheRowsTests.swift": MatcherPackage.property("reportsMade", "#expect(make().report() == value)")
        ]) == ["aliased": ["BuildRows.normal"], "reportsMade": ["CacheRows.report"]])
    }

    @Test("""
        a free function needs a bare or module-qualified call, a protocol extension's no type, an operator its \
        type, and a coder's call counts for the `Codable` type the test names
        """)
    func otherFunctions() throws {
        let tests = [
            MatcherPackage.property("folds", "#expect(fold([value]) == Lib.fold([value]))"),
            MatcherPackage.property("foldsElsewhere", "#expect(paper.fold([value]) == value)"),
            MatcherPackage.property("foldsLabelled", "#expect(fold(by: [value]) == value)"),
            MatcherPackage.property("tallies", "#expect([value].tally() == 0)"),
            MatcherPackage.property("empties", "#expect(Array<Int>.nothing() == value)"),
            MatcherPackage.property("weighs", "_ = Weight() + Weight()"),
            MatcherPackage.property("adds", "#expect(value + 1 > value)"),
            MatcherPackage.property("encodes", "_ = try? JSONEncoder().encode(Entry())"),
            MatcherPackage.property("encodesDate", "_ = try? JSONEncoder().encode(Date())"),
            MatcherPackage.property("encodesOther", "_ = try? JSONEncoder().encode(value)")
        ]
        #expect(try MatcherPackage.checked(["RowTests.swift": tests.joined()]) == [
            "folds": ["fold"],
            "tallies": ["Sequence.tally"],
            "empties": ["Sequence.nothing"],
            "weighs": ["Weight.+"],
            "encodes": ["Entry.encode"],
            "encodesDate": ["Date.encode"]
        ])
    }

    @Test("""
        an unlabelled call names only the overload without labels, a name on the type without a call any of them, \
        and one with labels the method they fit
        """)
    func overloads() throws {
        let tests = [
            MatcherPackage.property("plain", "_ = BuildRows.normal(\"a\")"),
            MatcherPackage.property("keeping", "_ = BuildRows.normal(\"a\", keeping: value)"),
            MatcherPackage.property("named", "_ = [\"a\"].map(BuildRows.normal)"),
            MatcherPackage.property("labelled", "let scale = BuildRows.scaled(by:); _ = scale(row)(value)"),
            MatcherPackage.property("applied", "_ = BuildRows.scaled(by:)(row)(value)"),
            MatcherPackage.property("aliasedClosure", "_ = CacheRows().matching { $0 > value }")
        ]
        #expect(try MatcherPackage.checked(["RowTests.swift": tests.joined()]) == [
            "plain": ["BuildRows.normal"],
            "keeping": ["BuildRows.normalKeeping"],
            "named": ["BuildRows.normal", "BuildRows.normalKeeping"],
            "labelled": ["BuildRows.scaled"],
            "applied": ["BuildRows.scaled"],
            "aliasedClosure": ["CacheRows.matching"]
        ])
    }

    @Test("""
        neither an implicit member, `self` in the test's own suite, another type's static property, nor a trailing \
        closure where the parameter is no function counts for a method or property of the type the test names
        """)
    func receivers() throws {
        let tests = [
            MatcherPackage.property("implicit", "_ = BuildRows(); let step: Step = .scaled(by: value)"),
            MatcherPackage.property("own", "_ = BuildRows(); _ = self.report(); _ = Self.scaled(by: value)"),
            MatcherPackage.property("otherStatic", "_ = BuildRows(); _ = Paper.empty"),
            MatcherPackage.property("itsStatic", "_ = BuildRows.empty"),
            MatcherPackage.property("closure", "_ = BuildRows(); _ = [value].contains { $0 == 1 }"),
            MatcherPackage.property("contained", "_ = BuildRows().contains(value)"),
            MatcherPackage.property("visits", "BuildRows().each { _ in }")
        ]
        #expect(try MatcherPackage.checked(["RowTests.swift": "struct RowTests {\n\(tests.joined())}\n"]) == [
            "itsStatic": ["BuildRows.empty"],
            "contained": ["BuildRows.contains"],
            "visits": ["BuildRows.each"]
        ])
    }

    @Test("""
        a member of a type the package doesn't declare needs no type named, except an operator; one of an extension \
        written with generic arguments is the type's
        """)
    func extendedTypes() throws {
        let tests = [
            MatcherPackage.property("trims", "_ = \"a\".trimmed()"),
            MatcherPackage.property("adds", "_ = value + 1"),
            MatcherPackage.property("sums", "_ = Stack<Int>().summed()"),
            MatcherPackage.property("sumsOther", "_ = tally.summed()"),
            MatcherPackage.property("composes", "_ = Stack<(Int) -> Int>().composed()"),
            MatcherPackage.property("composesOther", "_ = tally.composed()")
        ]
        #expect(try MatcherPackage.checked(["RowTests.swift": tests.joined()]) == [
            "trims": ["String.trimmed"],
            "sums": ["Stack.summed"],
            "composes": ["Stack.composed"]
        ])
    }

    @Test("""
        a static property is read implicitly beside another type's, a global by its name where the test's own code \
        has no such function, and none on `self` in the test's own suite
        """)
    func properties() throws {
        let suite = """
            struct TotalTests {
                let total = 5
                private static func total(_ value: Int) -> Int { value }
                \(MatcherPackage.property("ownTotal", "_ = BuildRows(); _ = self.total"))
                \(MatcherPackage.property("ownHelper", "_ = BuildRows(); _ = Self.total(value)"))
                \(MatcherPackage.property("itsTotal", "_ = self.total; let rows = BuildRows(); _ = rows.total"))
            }
            extension BuildRows {
                init(sample: Int) { self.init() }
                func isTotalled() -> Bool { self.total == 1 }
            }
            \(MatcherPackage.property("throughExtension", "_ = make().isTotalled()"))
            """
        let tests = [
            MatcherPackage.property("implicit", "let rows: BuildRows = .empty; _ = (rows, CacheRows.empty)"),
            MatcherPackage.property("inherited", "_ = Array<Int>.nowhere"),
            MatcherPackage.property("global", "_ = origin + value"),
            MatcherPackage.property("module", "_ = Lib.origin"),
            MatcherPackage.property("elsewhere", "_ = paper.origin"),
            MatcherPackage.property("local", "let origin = value; _ = origin")
        ]
        let shadowed = "private func origin() -> Int { 1 }\n" + MatcherPackage.property("helper", "_ = origin()")
        #expect(try MatcherPackage.checked([
            "TotalTests.swift": suite,
            "ReadTests.swift": tests.joined(),
            "OriginTests.swift": shadowed
        ]) == [
            "itsTotal": ["BuildRows.total"],
            "throughExtension": ["BuildRows.total"],
            "implicit": ["BuildRows.empty", "CacheRows.empty"],
            "inherited": ["Sequence.nowhere"],
            "global": ["origin"],
            "module": ["origin"]
        ])
    }

    @Test("an initialiser is checked by a call of its type or of a typealias of it")
    func initialisers() throws {
        let tests = [
            MatcherPackage.property("direct", "_ = BuildRows()"),
            MatcherPackage.property("spelled", "_ = BuildRows.init()"),
            MatcherPackage.property("aliased", "_ = Handle()"),
            MatcherPackage.property("labelled", "_ = BuildRows(count: value)"),
            MatcherPackage.property("other", "_ = CacheRows()")
        ]
        let measured = try MatcherPackage.measured(["RowTests.swift": tests.joined()])
        #expect(try MatcherPackage.tests(of: "Lib::BuildRows::init()", in: measured) == [
            "aliased", "direct", "spelled"
        ])
    }

    @Test("""
        a library's typealias names its type, a test target's only there, and a private one only in its file; a \
        file of the type's property tests counts beside its other tests', and one named for another type doesn't
        """)
    func aliasesAndFiles() throws {
        let suite = { (type: String, name: String) in
            "private typealias Sut = \(type)\n" + MatcherPackage.property(name, "_ = Sut.normal(\"a\")")
        }
        #expect(try MatcherPackage.checked([
            "FirstTests.swift": suite("BuildRows", "first"),
            "SecondTests.swift": suite("CacheRows", "second"),
            "HandleTests.swift": MatcherPackage.property("handles", "_ = Handle.normal(\"a\")"),
            "CacheRowsTests.swift": "@Test func example() { #expect(true) }\n",
            "CacheRowsPropertyTests.swift": MatcherPackage.property("beside", "_ = make().report()"),
            "ElsewhereTests.swift": MatcherPackage.property("elsewhere", "_ = Elsewhere.normal(\"a\")"),
            "StackFrameTests.swift": MatcherPackage.property("frames", "_ = make().summed()"),
            "StackTests.swift": MatcherPackage.property("stacks", "_ = make().summed()")
        ]) == [
            "first": ["BuildRows.normal"],
            "second": ["CacheRows.normal"],
            "handles": ["BuildRows.normal"],
            "beside": ["CacheRows.report"],
            "stacks": ["Stack.summed"]
        ])
        // `ParserOptions` is a type of its own, not a topic of `Parser`.
        let isNamed = { (test: String, subjects: Set<String>) in
            TestNameMatcher.isNamed(test, forFile: "Sources/Lib/Parser.swift", typeName: "Parser", among: subjects)
        }
        #expect(isNamed("ParserOptions", ["Parser"]))
        #expect(isNamed("ParserOptions", ["Parser", "ParserOptions"]) == false)
        #expect(isNamed("Parser", ["Parser"]))
    }

    @Test("a name the test's own code declares isn't the free function's: a helper, a property, a local or a parameter")
    func shadowed() throws {
        let suite = """
            struct FoldTests {
                private func fold(_ values: [Int]) -> Int { 1 }
                \(MatcherPackage.property("helper", "_ = fold([value])"))
                \(MatcherPackage.property("helperPassed", "_ = [[value]].map(fold)"))
                \(MatcherPackage.property("module", "_ = Lib.fold([value])"))
            }
            """
        let property = """
            struct ValueTests {
                let fold = { (values: [Int]) in 1 }
                \(MatcherPackage.property("property", "_ = fold([value])"))
            }
            """
        let tests = [
            MatcherPackage.property("local", "let fold = { (values: [Int]) in 1 }; _ = fold([value])"),
            MatcherPackage.property("parameter", "_ = [value].map { fold in fold }"),
            MatcherPackage.property("passed", "_ = [[value]].map(fold)")
        ]
        #expect(try MatcherPackage.checked([
            "FoldTests.swift": suite,
            "ValueTests.swift": property,
            "RowTests.swift": tests.joined()
        ]) == ["module": ["fold"], "passed": ["fold"]])
    }
}
