@testable import SwiftStatsCore
import Testing

/// Declarations marked as kept with SwiftLint's comment for its rule
/// `unused_declaration` (M7, PRD §7.6a), which outskirts doesn't read: the
/// lines the comment marks, and which entries on them it leaves out. On
/// small files, with hand-written entries.
@Suite("Declarations marked as kept")
struct KeptMarksTests {
    /// The marked lines of `source`.
    private static func lines(_ source: String) -> [Int] {
        KeptMarks.lines(in: EffectHarness.parsed(source, path: UnusedSource.file)).sorted()
    }

    @Test("the comment marks its own line, the next or the previous one, as SwiftLint reads it", arguments: [
        ("\nfunc a() {} // swiftlint:disable:this unused_declaration", 2),
        ("\n// swiftlint:disable:next unused_declaration\nfunc a() {}", 3),
        ("\nfunc a() {}\n// swiftlint:disable:previous unused_declaration\n", 2),
        ("\nfunc a() {} // swiftlint:disable:this force_cast unused_declaration missing_docs", 2),
        ("\nfunc a() {} // swiftlint:disable:this unused_declaration - used under #if os(Linux) only", 2),
        ("\nfunc a() {} // For Linux. swiftlint:disable:this unused_declaration", 2),
        ("\nfunc a() {\n    // swiftlint:disable:previous unused_declaration\n}", 2)
    ])
    func marked(source: String, line: Int) {
        #expect(Self.lines(source) == [line])
    }

    @Test("another command, another rule or other text marks nothing", arguments: [
        "func a() {} // swiftlint:disable:this all",
        "func a() {} // swiftlint:disable:this unused_import",
        "func a() {} // swiftlint:disable:this unused_declarations",
        "func a() {} // swiftlint:disable:this force_cast - not unused_declaration",
        "func a() {} // swiftlint:enable:this unused_declaration",
        "func a() {} // swiftlint:disable: this unused_declaration",
        "func a() {} /* swiftlint:disable:this unused_declaration */",
        "/// swiftlint:disable:next unused_declaration\nfunc a() {}",
        "// swiftlint:disable unused_declaration\nfunc a() {}\n// swiftlint:enable unused_declaration",
        "let a = \"// swiftlint:disable:this unused_declaration\"",
        "func a() {} // unused_declaration"
    ])
    func unmarked(source: String) {
        #expect(Self.lines(source).isEmpty)
    }

    @Test("every declaration whose name is on a marked line is kept, with attributes above it or not")
    func classes() throws {
        let source = """
            let first = 1, second = 2 // swiftlint:disable:this unused_declaration
            // swiftlint:disable:next unused_declaration
            func below() {}
            @available(macOS 14, *)
            @inline(never)
            func attributed() {} // swiftlint:disable:this unused_declaration
            func beside() {}
            """
        let entries: [UnusedSource.Entry] = [
            .unused("var.global", "let first"), .unused("var.global", "1, second"),
            .unused("function.free", "func below"), .unused("function.free", "func attributed"),
            .unused("function.free", "func beside")
        ]

        #expect(try UnusedSource.classes(entries, in: source) == [.marked, .marked, .marked, .marked, .production])
    }

    @Test("a parameter or an import on a marked line, and a declaration with another hint, stay production code")
    func others() throws {
        let source = """
            import Foundation // swiftlint:disable:this unused_declaration
            func kept(count: Int) {} // swiftlint:disable:this unused_declaration
            """
        let entries = [
            UnusedSource.Entry.unused("module", "import Foundation"),
            UnusedSource.Entry(
                written: "func kept(count",
                kind: "var.parameter",
                name: "count",
                usr: "param-count-kept(count:)-s:3Lib",
                hint: "unused"
            ),
            UnusedSource.Entry(
                written: "func kept",
                kind: "function.free",
                name: "kept(count:)",
                usr: "s:3Lib4kept5countySi_tF",
                hint: "redundantPublicAccessibility"
            )
        ]

        #expect(try UnusedSource.classes(entries, in: source) == [.production, .production, .production])
    }
}
