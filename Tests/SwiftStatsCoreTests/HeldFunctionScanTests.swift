@testable import SwiftStatsCore
import Testing

/// Which functions a test target's property holds as values (PRD §7.11,
/// issue 58).
@Suite("Held function scan")
struct HeldFunctionScanTests {
    @Test("""
        a property holds a function where it is a value: in a list, a dictionary, a tuple, a type's initialiser, an \
        enum case, a conditional or a getter's result; not in a closure called on the spot or one that makes inputs
        """)
    func heldFunctions() throws {
        let holders = [
            "keyed": "= [\"a\": BuildRows.normal]",
            "cases": "= [Case(name: \"a\", run: BuildRows.normal), .init { BuildRows.normal($0) }]",
            "implied": ": Case = .run(BuildRows.normal)",
            "piped": "= \"a\" |> BuildRows.normal",
            "joined": "= [BuildRows.normal] + other",
            "chosen": "= isFast ? BuildRows.normal : other",
            "composed": ": Gen<String> = .compose { BuildRows.normal(\"a\") }",
            "either": "= isFast ? other : isSlow ? BuildRows.normal : another",
            "afterwards": "= count > 1 ? other : [BuildRows.normal] + others",
            "typed": "= [BuildRows.normal] as [Run]",
            "branched": ": Run { if isFast { return BuildRows.normal }; return other }",
            "switched": ": Run { switch self { case .fast: BuildRows.normal; default: other } }",
            "applied": "= { BuildRows.normal(\"a\") }()",
            "drawn": "= Gen.string().map { BuildRows.normal($0) }",
            "generated": "= Gen { BuildRows.normal(\"a\") }",
            "chained": "= BuildRows.normal(\"a\").first",
            "constant": "= BuildRows.empty"
        ]
        let suites = holders.map { name, value in
            """
            struct \(name.capitalized)Tests {
                static \(value.contains("= ") ? "let" : "var") held \(value)
                \(MatcherPackage.property(name, "_ = Self.held"))
            }

            """
        }
        let checked = try MatcherPackage.checked(["RowTests.swift": suites.sorted().joined()])
        #expect(checked.filter { $0.value.contains("BuildRows.normal") }.keys.sorted() == [
            "afterwards", "branched", "cases", "chosen", "either", "implied", "joined", "keyed", "switched", "typed"
        ])
        #expect(checked["constant"] == nil)
    }
}
