//
//  ModuleNamesTests.swift
//  SwiftStatsCoreTests
//
//  A package's two module names (M7b, design §1.2): a dashed target's C99
//  name and back, the C99 name the description gives kept over the
//  computed one, names that aren't a package target's C99 name kept as
//  they are, and a C99 name two targets share warned about, the first
//  target in code point order keeping it, several such warnings in NFC
//  order (also where NFC and code point order disagree), in the scan's
//  warnings too.
//

@testable import SwiftStatsCore
import Testing

/// SwiftCodeMetrics' module names and SwiftStats' target names.
@Suite("Module names")
struct ModuleNamesTests {
    /// A library target named `name`, with `c99name` when given.
    private static func target(_ name: String, c99name: String? = nil) -> DescribedTarget {
        DescribedTarget(
            name: name,
            type: "library",
            moduleType: "SwiftTarget",
            path: "Sources/\(name)",
            sources: ["\(name).swift"],
            c99name: c99name
        )
    }

    @Test("a dashed target maps to its C99 name and back, and plain names map to themselves")
    func dashedMapping() {
        let names = ModuleNames(targets: [Self.target("CouplingCore"), Self.target("coupling-base")])

        #expect(names.c99(of: "coupling-base") == "coupling_base")
        #expect(names.target(of: "coupling_base") == "coupling-base")
        #expect(names.c99(of: "CouplingCore") == "CouplingCore")
        #expect(names.target(of: "CouplingCore") == "CouplingCore")
        #expect(names.warnings.isEmpty)
    }

    @Test("the description's C99 name is the one used, and the computed one isn't a package name")
    func describedName() {
        let names = ModuleNames(targets: [Self.target("x-y", c99name: "given")])

        #expect(names.c99(of: "x-y") == "given")
        #expect(names.target(of: "given") == "x-y")
        #expect(names.target(of: "x_y") == "x_y")
    }

    @Test("names that aren't a package target's C99 name are kept, a target name among them")
    func otherNamesKept() {
        let names = ModuleNames(targets: [Self.target("coupling-base")])

        #expect(names.target(of: "Foundation") == "Foundation")
        #expect(names.target(of: "ArgumentParser") == "ArgumentParser")
        #expect(names.target(of: "coupling-base") == "coupling-base")
        #expect(names.c99(of: "other-tool") == "other_tool")
    }

    @Test("a C99 name two targets share is warned about, and the first target in code point order keeps it")
    func clash() {
        let names = ModuleNames(targets: [Self.target("a_b"), Self.target("a-b")])

        #expect(names.target(of: "a_b") == "a-b")
        #expect(names.c99(of: "a_b") == "a_b")
        #expect(names.warnings == [
            ScanWarning(file: nil, message: "targets a-b and a_b share the C99 name a_b; coupling uses a-b")
        ])
    }

    @Test("the first of two clashing targets is decided by code points, not by canonical order")
    func clashByCodePoints() {
        // `é` precomposed sorts first canonically ("éa" < "éb"), `e` and a
        // combining accent first by code points (U+0065 < U+00E9).
        let precomposed = "\u{E9}a"
        let decomposed = "e\u{301}b"
        let names = ModuleNames(targets: [
            Self.target(precomposed, c99name: "shared"),
            Self.target(decomposed, c99name: "shared")
        ])

        #expect(Array(names.target(of: "shared").unicodeScalars) == Array(decomposed.unicodeScalars))
        let message = "targets \(decomposed) and \(precomposed) share the C99 name shared; coupling uses \(decomposed)"
        #expect(names.warnings.map { Array($0.message.utf8) } == [Array(message.utf8)])
    }

    @Test("several clashes are warned in NFC order of their messages, not in the order they were found")
    func clashesListed() {
        // Targets are taken a, b, c, d: c's clash with b is found before
        // d's with a, but the warning naming a comes first.
        let names = ModuleNames(targets: [
            Self.target("d", c99name: "first"),
            Self.target("c", c99name: "second"),
            Self.target("b", c99name: "second"),
            Self.target("a", c99name: "first")
        ])

        #expect(names.warnings.map(\.message) == [
            "targets a and d share the C99 name first; coupling uses a",
            "targets b and c share the C99 name second; coupling uses b"
        ])
        #expect(names.target(of: "first") == "a")
        #expect(names.target(of: "second") == "b")
    }

    @Test("clashes whose messages NFC and code points order apart are listed in NFC order")
    func clashesInNFCOrder() {
        // "Ze\u{301}" comes before "Zf" by code points (U+0065 < U+0066)
        // and after it by NFC ("Z\u{E9}", U+00E9 > U+0066), so the clash
        // naming Zf comes first though Ze\u{301}'s is found first.
        let accented = "Ze\u{301}"
        let names = ModuleNames(targets: [
            Self.target("Zf", c99name: "one"),
            Self.target("Zf2", c99name: "one"),
            Self.target(accented, c99name: "two"),
            Self.target("\(accented)2", c99name: "two")
        ])
        let expected = [
            "targets Zf and Zf2 share the C99 name one; coupling uses Zf",
            "targets \(accented) and \(accented)2 share the C99 name two; coupling uses \(accented)"
        ]

        #expect(names.warnings.map { Array($0.message.unicodeScalars) } == expected.map { Array($0.unicodeScalars) })
    }

    @Test("a scan lists the clash among its warnings")
    func scanWarns() throws {
        let package = try TemporaryPackage(
            ["Sources/a_b/One.swift": "func one() {}\n", "Sources/a-b/Two.swift": "func two() {}\n"],
            targets: [
                DescribedTarget(
                    name: "a_b",
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "Sources/a_b",
                    sources: ["One.swift"]
                ),
                DescribedTarget(
                    name: "a-b",
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "Sources/a-b",
                    sources: ["Two.swift"]
                )
            ]
        )
        defer { package.remove() }

        let report = try package.scan(tools: SnapshotHarness.noTools)

        #expect(report.warnings.contains(
            ScanWarning(file: nil, message: "targets a-b and a_b share the C99 name a_b; coupling uses a-b")
        ))
    }
}
