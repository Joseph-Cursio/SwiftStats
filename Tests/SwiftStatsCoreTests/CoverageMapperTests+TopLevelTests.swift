import Foundation
@testable import SwiftStatsCore
import Testing

/// Which test targets ran a program's top-level code (M5), whose entry the
/// profiles name with its source path in front.
extension CoverageMapperTests {
    /// Two programs, each with an `async_Main`.
    private static func twoPrograms() throws -> Measured {
        let targets = ["One", "Two"].map { name in
            DescribedTarget(
                name: name,
                type: "executable",
                moduleType: "SwiftTarget",
                path: "Sources/\(name)",
                sources: ["main.swift"]
            )
        }
        let text = "await Task.yield()\n"
        let files = ["Sources/One/main.swift": text, "Sources/Two/main.swift": text]
        return try measured(TemporaryPackage(files, targets: targets))
    }

    /// The test targets that ran the top-level code of each of
    /// `twoPrograms`, by module, when the test processes' counts are
    /// `counts`, with `@ROOT@` the real root.
    private static func topLevelTargets(counts: [String: Int64]) throws -> [String: [String]] {
        let programs = try twoPrograms()
        let paths = ["One", "Two"].map { #""@ROOT@/Sources/\#($0)/main.swift""# }
        let files = paths.map { #"{"filename":\#($0),"segments":[]}"# }
        let functions = paths.map { path in
            #"{"name":"async_Main","count":1,"filenames":[\#(path)],"regions":[[1,1,1,19,1,0,0,0]]}"#
        }
        let located = counts.map { ($0.key.replacingOccurrences(of: "@ROOT@", with: programs.realRoot), $0.value) }
        let report = try report(
            files: files.joined(separator: ","),
            functions: functions.joined(separator: ","),
            counts: Dictionary(uniqueKeysWithValues: located),
            small: programs
        )
        return Dictionary(uniqueKeysWithValues: report.records.map { record in
            (record.key.components(separatedBy: "::")[0], record.testTargets)
        })
    }

    @Test("""
        the test target that ran one program's top-level code is given for that program, and not for another \
        whose entry has the same name
        """, arguments: [":", ";"])
    func topLevelTestTargets(separator: String) throws {
        let targets = try Self.topLevelTargets(counts: ["@ROOT@/Sources/One/main.swift\(separator)async_Main": 1])

        #expect(targets == ["One": ["LibTests"], "Two": []])
    }

    @Test("a count with the entry's own source path goes before one of the plain name, which counts without it")
    func plainNameCounts() throws {
        let targets = try Self.topLevelTargets(counts: ["@ROOT@/Sources/One/main.swift:async_Main": 0, "async_Main": 1])

        #expect(targets == ["One": [], "Two": ["LibTests"]])
    }

    @Test("a mangled name is found without a path, and so is one that holds a colon")
    func namesWithoutPaths() {
        let profiles = Self.profiles(["$s3Lib5firstSiyF": 2, "-[Foo bar:baz:]": 3])
        let count = { (name: String, bundle: String) in
            profiles.count(
                of: CoverageExportFunction(name: name, count: 0, filenames: ["/p/Lib.swift"], regions: []),
                in: bundle
            )
        }

        #expect(count("$s3Lib5firstSiyF", "LibTests") == 2)
        #expect(count("-[Foo bar:baz:]", "LibTests") == 3)
        #expect(count("$s3Lib6secondSiyF", "LibTests") == 0)
        #expect(count("$s3Lib5firstSiyF", "OtherTests") == 0)
    }
}
