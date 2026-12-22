@testable import SwiftStatsCore
import Testing

/// Attributes put where Swift doesn't allow them, which swift-syntax also
/// gives a copy of with no text where they belong (issue 70): what a
/// closure in one declares is recorded once, where it is written.
@Suite("Missing attributes")
struct MissingAttributesTests {
    /// The type records of `source`, each its name and where it starts.
    private static func types(_ source: String) -> [String] {
        CollectorHarness.types(source).map { record in
            "\(record.name) \(record.range.start.line):\(record.range.start.column)"
        }
    }

    @Test(
        "a type in a misplaced attribute's closure has one record, where it is written",
        arguments: [
            (
                "struct Oat {}\n#if compiler(>=99)\nlet @Foo({ struct Crate { var oat: Oat? } }) x = 1\n#endif\n",
                ["Oat 1:1", "Crate 3:12"]
            ),
            ("let @Foo({ struct Crate {} }) x = 1\n", ["Crate 1:12"]),
            ("var @A({ struct One {} }) @B({ enum Two {} }) q: Int\n", ["One 1:10", "Two 1:32"]),
            ("class K {\n  var @A({ actor In {} }) y = 2\n}\n", ["K 1:1", "In 2:12"]),
            ("@A({ let @B({ struct X {} }) x = 1 }) var y = 2\n", ["X 1:15"]),
            ("func f() { let @A({ struct L {} }) z = 3 }\n", ["L 1:21"]),
            ("@A({ struct Fine {} }) let x = 1\nlet y: = 2\n", ["Fine 1:6"])
        ]
    )
    func typesOnce(source: String, expected: [String]) {
        #expect(Self.types(source) == expected)
    }

    @Test("a function in a misplaced attribute's closure has one record")
    func functionsOnce() {
        let records = CollectorHarness.collect("let @Foo({ func inner() { if true {} } }) x = 1\n")

        #expect(records.map(\.name) == ["inner"])
        #expect(records.map(\.range.start.column) == [12])
    }

    @Test("the tree keeps its text, and one with nothing to take out stays as parsed")
    func textKept() {
        for source in ["let @Foo({ struct Crate {} }) x = 1\n", "let x: = 1 // é\n", "@A let x = 1\n"] {
            #expect(SourceDecoding.parse(source).description == source)
        }
    }
}
