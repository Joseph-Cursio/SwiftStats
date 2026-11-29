@testable import SwiftStatsCore
import Testing

/// Which bodies carry line hashes, for similar-body tracing (PRD §7.13):
/// a body's last line counts when the file ends without a line break, and
/// a body of fewer than three hashable lines carries none.
extension HistoryTests {
    /// The line hashes of `source`, a file of module `Lib`, by key.
    private static func lineHashes(_ source: String) -> [String: [UInt64]] {
        HistoryParser.parse(source, path: "Sources/Lib/Sum.swift", module: "Lib", isTest: false).lines
    }

    @Test("a function ending a file with no final line break keeps its body's line hashes")
    func noFinalLineBreak() {
        let source = "func f() -> Int {\n    let a = 1\n    let b = 2\n    let c = 3\n    return a + b + c\n}"

        #expect(Self.lineHashes(source)["Lib::func f() -> Int"]?.count == 4)
    }

    @Test("bodies of no, one or two hashable lines carry no line hashes; one of four does")
    func shortBodiesUnhashed() {
        let source = """
            func zero() {
            }
            func one() {
                print(1)
            }
            func two() {
                print(1)
                print(2)
            }
            func four() {
                print(1)
                print(2)
                print(3)
                print(4)
            }

            """

        #expect(Self.lineHashes(source).keys.sorted() == ["Lib::func four()"])
    }
}
