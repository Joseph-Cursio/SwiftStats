//
//  LawScopeTests+Spelled.swift
//  SwiftStatsCoreTests
//
//  Law detection over two types whose names differ only in how an accent
//  is encoded, equal to `String`'s `==` and two types to Swift (issue 77):
//  every conformance, witness and check is the type's it is written for,
//  so the pairs are those two plainly different names would give.
//

@testable import SwiftStatsCore
import Testing

extension LawScopeTests {
    /// The law report of a package whose production file declares
    /// `names[0]`, with `modifier`, and `names[1]`, each with witnesses,
    /// an extension, a file-scope operator and an alias of its own, and
    /// whose tests check one beside local, generic and associated types
    /// named as the other.
    private static func report(_ names: [String], modifier: String) -> LawReport {
        let (one, two) = (names[0], names[1])
        let production = """
            \(modifier)struct \(one): Hashable { var value = 1; struct Inner: Equatable {} }
            struct \(two): Codable { var value = 1; struct Inner: Hashable {} }
            extension \(two): Equatable { static func == (lhs: \(two), rhs: \(two)) -> Bool { true } }
            extension \(one): Comparable {}
            private func < (lhs: \(one), rhs: \(one)) -> Bool { true }
            func < (lhs: \(two), rhs: \(one)) -> Bool { true }
            extension \(two): Comparable {}
            struct Host { typealias \(one) = Int; typealias \(two) = Plain }
            struct Plain: Equatable {}
            """
        let tests = """
            func local() async throws {
                struct \(one) {}
                try await checkEquatablePropertyLaws(for: \(two).self)
                try await checkHashablePropertyLaws(for: \(one).self)
            }
            func generic<\(one)>(_: \(one)) async throws { try await checkCodablePropertyLaws(for: \(two).self) }
            func alias() async throws {
                typealias \(one) = Plain
                try await checkHashablePropertyLaws(for: \(two).Inner.self)
            }
            protocol Suite { associatedtype \(one) }
            extension Suite { func run() async throws { try await checkComparablePropertyLaws(for: \(two).self) } }
            func hosted() async throws { try await checkEquatablePropertyLaws(for: Host.\(two).self) }
            """
        return LawCheckCollector.detect([
            LawHarness.facts(production, file: "Sources/Core/A.swift", module: "Core", isTest: false),
            LawHarness.facts(tests, file: "Tests/CoreTests/T.swift", module: "CoreTests", isTest: true)
        ], generatedFiles: [])
    }

    /// `report`'s pairs, each as its bytes.
    private static func pairs(_ report: LawReport) -> [[UInt8]] {
        report.checks.map { Array(LawCheckTests.describe($0).utf8) }
    }

    @Test("""
        two types whose names differ only in Unicode form, one private or neither, get the pairs two other names \
        would, whatever local, generic or associated type is named as the other
        """, arguments: SpelledTypeTests.orders, ["", "private "])
    func spelledTypes(names: [String], modifier: String) {
        let plain = ["Alpha", "Bravo"]
        let expected = Self.report(plain, modifier: modifier)
        let report = Self.report(names, modifier: modifier)
        let renamed = expected.checks.map { check in
            let text = LawCheckTests.describe(check)
            return Array(text.replacing(plain[0], with: names[0]).replacing(plain[1], with: names[1]).utf8)
        }

        let segment = modifier.isEmpty ? "" : " @ Sources/Core/A.swift"
        #expect(expected.checks.map(LawCheckTests.describe) == [
            "Core::Alpha\(segment) Comparable declared custom notRun - Sources/Core/A.swift:4",
            "Core::Alpha\(segment) Hashable declared synthesized notRun - Sources/Core/A.swift:1",
            "Core::Alpha.Inner\(segment) Equatable declared synthesized notRun - Sources/Core/A.swift:1",
            "Core::Bravo Codable declared synthesized run call Sources/Core/A.swift:2",
            "Core::Bravo Comparable declared synthesized run call Sources/Core/A.swift:7",
            "Core::Bravo Equatable declared custom run call Sources/Core/A.swift:3",
            "Core::Bravo.Inner Hashable declared synthesized run call Sources/Core/A.swift:2",
            "Core::Plain Equatable declared synthesized run call Sources/Core/A.swift:9"
        ].sorted { NFC.precedes($0, $1) })
        #expect(Set(Self.pairs(report)) == Set(renamed) && report.checks.count == renamed.count)
        #expect(report.unresolvedCalls == expected.unresolvedCalls)
        #expect(report.ambiguousNames == expected.ambiguousNames)
    }

    @Test("two such types' pairs list one type after the other, in code point order", arguments:
        SpelledTypeTests.orders)
    func spelledOrder(names: [String]) {
        let types = Self.report(names, modifier: "").checks.map(\.type).filter { $0.contains(".") == false }
        let bytes = types.map { Array($0.utf8) }
        let first = Array(("Core::" + SpelledFacts.decomposed).utf8)
        let last = Array(("Core::" + SpelledFacts.composed).utf8)

        let spelled = bytes.filter { $0 == first || $0 == last }
        // The NFD type has two pairs in one order of the names, three in the other.
        let count = names[0].utf8.elementsEqual(SpelledFacts.decomposed.utf8) ? 2 : 3
        #expect(spelled.count == 5)
        #expect(spelled == Array(repeating: first, count: count) + Array(repeating: last, count: 5 - count))
    }

    @Test("an ambiguous name counts once for each of its spellings", arguments: SpelledTypeTests.orders)
    func spelledAmbiguousNames(names: [String]) {
        let types = names.map { "public struct \($0): Equatable {}\n" }.joined()
        let checks = names.map { "try await checkEquatablePropertyLaws(for: \($0).self)" }.joined(separator: "\n")
        let report = LawCheckCollector.detect([
            LawHarness.facts(types, file: "Sources/Core/A.swift", module: "Core", isTest: false),
            LawHarness.facts(types, file: "Sources/Extras/B.swift", module: "Extras", isTest: false),
            LawHarness.facts(
                "func check() async throws {\n\(checks)\n}\n",
                file: "Tests/CoreTests/T.swift",
                module: "CoreTests",
                isTest: true
            )
        ], generatedFiles: [])

        #expect(report.ambiguousNames.map { Array($0.utf8) }
            == [SpelledFacts.decomposed, SpelledFacts.composed].map { Array($0.utf8) })
    }

    @Test("a type named as a target in the other form isn't that target's qualifier", arguments:
        SpelledTypeTests.orders)
    func spelledModule(names: [String]) {
        let (module, type) = (names[0], names[1])
        let production = """
            struct \(type): Hashable { struct In: Equatable {} }
            struct In: Equatable {}
            extension \(type).In { struct Far: Equatable {} }
            """
        let tests = "func check() async throws { try await checkEquatablePropertyLaws(for: \(type).In.self) }\n"
        let report = LawCheckCollector.detect([
            LawHarness.facts(production, file: "Sources/A.swift", module: module, isTest: false),
            LawHarness.facts(tests, file: "Tests/T.swift", module: "CoreTests", isTest: true, modules: [module])
        ], generatedFiles: [])

        #expect(report.ambiguousNames.isEmpty)
        #expect(Set(Self.pairs(report)) == Set([
            "\(module)::In Equatable declared synthesized notRun - Sources/A.swift:2",
            "\(module)::\(type) Hashable declared synthesized notRun - Sources/A.swift:1",
            "\(module)::\(type).In Equatable declared synthesized run call Sources/A.swift:1",
            "\(module)::\(type).In.Far Equatable declared synthesized notRun - Sources/A.swift:3"
        ].map { Array($0.utf8) }))
    }
}
