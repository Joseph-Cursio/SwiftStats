import Foundation
@testable import SwiftStatsCore
import Testing

/// The coverage mapping's edge cases (M5) for code no record can hold
/// data for: top-level statements the compiler didn't compile, and files
/// that aren't Swift.
extension CoverageMapperTests {
    /// The mapping of an export of `files` and `functions` onto the
    /// executable target `name`, whose `Sources/Lib/Lib.swift` holds `text`.
    private static func mapping(
        files: String,
        functions: String,
        text: String,
        executable name: String
    ) throws -> CoverageReport {
        let target = DescribedTarget(
            name: name,
            type: "executable",
            moduleType: "SwiftTarget",
            path: "Sources/Lib",
            sources: ["Lib.swift"]
        )
        let package = try TemporaryPackage(["Sources/Lib/Lib.swift": text], targets: [target])
        return try report(files: files, functions: functions, counts: [:], small: measured(package))
    }

    @Test("""
        top-level statements in a `#if` with no active clause, for which the compiler emits nothing, are skipped \
        lines; a top-level entry with no region on a statement line leaves the record null, not 0 of 0
        """)
    func inactiveTopLevelCode() throws {
        let lib = #""@ROOT@/Sources/Lib/Lib.swift""#
        let key = "Lib::<top-level code> @ Sources/Lib/Lib.swift"
        // The compiler's export of `main` here: one region, the global's.
        let inactiveOnly = try Self.mapping(
            files: #"{"filename":\#(lib),"segments":[[1,1,0,true,true,false],[1,15,0,false,false,false]]}"#,
            functions: #"{"name":"main","count":0,"filenames":[\#(lib)],"regions":[[1,1,1,15,0,0,0,0]]}"#,
            text: "let config = 1\n#if os(Linux)\nprint(config)\n#endif\n"
        )
        let mixed = try Self.mapping(
            files: #"{"filename":\#(lib),"segments":[[1,1,0,true,true,false],[2,14,0,false,false,false]]}"#,
            functions: #"{"name":"main","count":0,"filenames":[\#(lib)],"#
                + #""regions":[[1,1,1,15,0,0,0,0],[2,1,2,14,0,0,0,0]]}"#,
            text: "let config = 1\nprint(config)\n#if os(Linux)\nprint(config)\nprint(config)\n#endif\n"
        )

        let record = try #require(inactiveOnly.records.first { $0.key == key })
        #expect(record.lines == nil)
        #expect(record.regions == nil)
        #expect(record.reason == CoverageMapper.noData)
        #expect(inactiveOnly.files.first?.skipped == [CoverageLineRange(start: 3, end: 3)])
        let ran = try #require(mixed.records.first { $0.key == key })
        #expect(ran.regions == CoverageTally(covered: 0, total: 1))
        #expect(mixed.files.first?.skipped == [CoverageLineRange(start: 4, end: 5)])
    }

    @Test("""
        the entry of top-level code that uses `await`, `async_Main` in every module, is split by statement lines \
        like `<module>_main`: a global first in the file doesn't take the statements with it
        """, arguments: ["Lib_main", "main", "async_Main"])
    func asyncTopLevelCode(name: String) throws {
        let lib = #""@ROOT@/Sources/Lib/Lib.swift""#
        let report = try Self.mapping(
            files: #"{"filename":\#(lib),"segments":[[1,1,0,true,true,false],[3,18,0,false,false,false]]}"#,
            functions: #"{"name":"\#(name)","count":0,"filenames":[\#(lib)],"#
                + #""regions":[[1,1,1,15,0,0,0,0],[2,1,2,14,0,0,0,0],[3,1,3,18,0,0,0,0]]}"#,
            text: "let config = 1\nprint(config)\nawait Task.yield()\n"
        )

        let record = try #require(report.records.first { $0.key == "Lib::<top-level code> @ Sources/Lib/Lib.swift" })
        #expect(record.regions == CoverageTally(covered: 0, total: 2))
        #expect(record.lines == CoverageTally(covered: 0, total: 2))
        let attachment = try #require(report.attachments.first)
        #expect(report.attachments.count == 1 && attachment.regions == CoverageTally(covered: 0, total: 1))
        #expect(report.unmapped.isEmpty)
    }

    @Test("""
        top-level code of an executable whose module name isn't its target's letters is found by the name SwiftPM \
        gives the module, whether it replaces a letter that isn't ASCII or keeps a character that is none
        """, arguments: [("\u{0218}tool", "_tool_main"), ("a\u{B7}b", "a\u{B7}b_main"), ("my-tool", "my_tool_main")])
    func replacedModuleName(target: String, entry: String) throws {
        let lib = #""@ROOT@/Sources/Lib/Lib.swift""#
        let report = try Self.mapping(
            files: #"{"filename":\#(lib),"segments":[[1,1,1,true,true,false],[2,9,0,false,false,false]]}"#,
            functions: #"{"name":"\#(entry)","count":1,"filenames":[\#(lib)],"#
                + #""regions":[[1,1,2,9,1,0,0,0],[2,1,2,9,1,0,0,0]]}"#,
            text: "let x = 1\nprint(x)\n",
            executable: target
        )

        let record = try #require(report.records.first { $0.key.contains("<top-level code>") })
        #expect(record.reason == nil)
        #expect(record.regions == CoverageTally(covered: 1, total: 1))
        #expect(report.unmapped.isEmpty)
    }

    @Test("""
        a C target's file, which SwiftPM instruments, is dropped as not Swift: neither another package's nor an \
        unmapped production file
        """)
    func cTargetFile() throws {
        let lib = #""@ROOT@/Sources/Lib/Lib.swift""#
        let cfoo = #""@ROOT@/Sources/CFoo/cfoo.c""#

        let report = try Self.mapping(
            files: #"{"filename":\#(lib),"segments":[]},{"filename":\#(cfoo),"segments":[[1,20,1,true,true,false]]}"#,
            functions: #"{"name":"cfoo","count":1,"filenames":[\#(cfoo)],"regions":[[1,20,1,32,1,0,0,0]]}"#,
            text: "public func first() -> Int {\n    1\n}\n"
        )

        let dropped = CoverageDropped(build: 0, outsideRoot: 0, testFiles: 0, otherPackage: 0, otherLanguage: 1)
        #expect(report.dropped == dropped)
        #expect(report.unmapped.isEmpty)
        #expect(report.files.map(\.file) == ["Sources/Lib/Lib.swift"])
    }
}
