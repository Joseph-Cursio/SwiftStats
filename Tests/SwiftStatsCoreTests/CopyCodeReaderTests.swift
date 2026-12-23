//
//  CopyCodeReaderTests.swift
//  SwiftStatsCoreTests
//
//  Reading the code divergent clones (PRD §8) compares from a repository's
//  commits, and finding functions and copies in it.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Copy code reader")
struct CopyCodeReaderTests {
    /// The texts of the tokens of the first family of `source`.
    static func tokens(_ source: String, in code: FileCode?) throws -> [String] {
        let family = try #require(CodeFixture.families(source, file: "Sum.swift").first)
        return try #require(code).tokens(of: family).map(\.text)
    }

    @Test("a package's files are read at each commit, from its folder of the repository")
    func packageInAFolder() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let (one, two) = ("func sum() -> Int { 1 }\n", "func sum() -> Int { 2 }\n")
        try repository.write(["Kit/Sum.swift": one, "Sum.swift": "func top() {}\n"])
        let first = try repository.commit("Add sum", day: 0)
        try repository.write(["Kit/Sum.swift": two])
        let second = try repository.commit("Edit sum", day: 1)
        let modules = ["Sum.swift": "Lib", "Gone.swift": "Lib"]

        let earlier = try CopyCodeReader.read(modules, commit: first, packagePath: "Kit", top: repository.root)
        let now = try CopyCodeReader.read(modules, commit: second, packagePath: "Kit", top: repository.root)
        let steps = try CopyCodeReader.readSteps(
            [second: modules, first: modules],
            from: first,
            to: second,
            packagePath: "Kit",
            top: repository.root
        )

        #expect(Array(earlier.keys) == ["Sum.swift"])
        #expect(try Self.tokens(one, in: earlier["Sum.swift"]).suffix(2) == ["1", "}"])
        #expect(try Self.tokens(one, in: now["Sum.swift"]).suffix(2) == ["2", "}"])
        // The commit of the earlier snapshot isn't after it.
        #expect(Array(steps.keys) == [second])
        let step = try #require(steps[second])
        #expect(Array(step.before.keys) == ["Sum.swift"])
        #expect(try Self.tokens(one, in: step.before["Sum.swift"]).suffix(2) == ["1", "}"])
        #expect(try Self.tokens(one, in: step.after["Sum.swift"]).suffix(2) == ["2", "}"])
    }

    @Test("a commit that renames a file is read on both sides, asked for by either path")
    func renamedFile() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let source = "func sum() -> Int {\n    let one = 1\n    let two = 2\n    return one + two\n}\n"
        try repository.write(["Sum.swift": source])
        let first = try repository.commit("Add sum", day: 0)
        try repository.move("Sum.swift", to: "Total.swift")
        let second = try repository.commit("Rename the file", day: 1)

        for path in ["Sum.swift", "Total.swift"] {
            let steps = try CopyCodeReader.readSteps(
                [second: [path: "Lib"]],
                from: first,
                to: second,
                packagePath: "",
                top: repository.root
            )
            let step = try #require(steps[second])
            #expect(Array(step.before.keys) == ["Sum.swift"])
            #expect(Array(step.after.keys) == ["Total.swift"])
        }
    }

    @Test("a file that isn't UTF-8 is left out, and one with a byte order mark counts it, as a scan does")
    func encodings() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let latin = Data("// caf".utf8) + Data([0xE9]) + Data("\nfunc sum() {}\n".utf8)
        try latin.write(to: repository.root.appendingPathComponent("Latin.swift"))
        try repository.write(["Marked.swift": "\u{FEFF}func sum() {}\n"])
        let commit = try repository.commit("Add files", day: 0)

        let read = try CopyCodeReader.read(
            ["Latin.swift": "Lib", "Marked.swift": "Lib"],
            commit: commit,
            packagePath: "",
            top: repository.root
        )

        #expect(Array(read.keys) == ["Marked.swift"])
        let name = SourceSpan(
            start: SourcePosition(line: 1, column: 9),
            end: SourcePosition(line: 1, column: 11)
        )
        #expect(read["Marked.swift"]?.tokens(in: name).map(\.text) == ["sum"])
    }

    @Test("a computed property's tokens are its accessors', and a function held twice isn't found")
    func families() throws {
        let source = """
        struct Box {
            var side = 1
            var area: Int {
                get { side * side }
                set { side = newValue }
            }
        }
        private func same() { a() }
        private func same() { b() }

        """
        let families = CodeFixture.families(source, file: "Box.swift")
        let code = try #require(CodeFixture.code(source, file: "Box.swift"))
        let area = try #require(families.first { $0.id.contains("area") })
        let same = families.filter { $0.id.contains("same") }

        #expect(code.tokens(of: area).map(\.text).joined(separator: " ")
            == "get { side * side } set { side = newValue }")
        #expect(same.count == 2)
        #expect(same.allSatisfy { code.tokens(of: $0).isEmpty })
    }
}
