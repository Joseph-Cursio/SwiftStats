import Foundation
@testable import SwiftStatsCore
import Testing

/// How the arguments in a compiler's response file are read, for the search
/// for an earlier scan's compile jobs (PRD §7.7).
@Suite("Response file")
struct ResponseFileTests {
    @Test(
        "arguments stand between white space, quoted as in a shell",
        arguments: [
            ("", []), (" \n\t\r\n", []), ("-o\n/a/b.o", ["-o", "/a/b.o"]), ("-o /a/b.o\r\n", ["-o", "/a/b.o"]),
            // As Swift's driver writes a path with a space and a quote in it.
            ("'/a/it'\\''s b/F.swift'\n-c", ["/a/it's b/F.swift", "-c"]),
            // As Clang does.
            ("\"/a/\\\"x\\\" \\\\b\" \"-c\"\n", ["/a/\"x\" \\b", "-c"]),
            ("'a\\b' a\\ b '' \"it's\" 'open end", ["a\\b", "a b", "", "it's", "open end"]),
            ("/é/\u{1F600}", ["/é/\u{1F600}"])
        ]
    )
    func arguments(text: String, expected: [String]) {
        #expect(ResponseFile(Array(text.utf8)).arguments == expected)
    }

    @Test("one that isn't UTF-8 is empty, and the others are read")
    func notText() {
        #expect(ResponseFile([47, 255, 10, 47, 97]).arguments == ["", "/a"])
    }

    @Test("a file is read, but not one that is gone, a folder, or a pipe nobody writes to")
    func files() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Response-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("arguments-1.resp").path
        try Data("-c\n/a.swift\n".utf8).write(to: URL(fileURLWithPath: file))
        let pipe = folder.appendingPathComponent("pipe").path
        try #require(mkfifo(pipe, 0o600) == 0)

        #expect(ResponseFile(at: file)?.arguments == ["-c", "/a.swift"])
        #expect(ResponseFile(at: file + "2") == nil)
        #expect(ResponseFile(at: folder.path) == nil)
        #expect(ResponseFile(at: pipe) == nil)
    }
}
