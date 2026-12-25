@testable import SwiftStatsCore
import Testing

/// Which subscripts leave their coverage to their accessors (M5).
extension CoverageMapperTests {
    /// Bodies of a shorthand subscript that hold a getter not its own.
    private static let getterBodies = [
        "var twice: Int { index * 2 }; return twice",
        "struct Way { var steps: Int = { struct Step { var size: Int { 1 } }; return Step().size }() }; "
            + "return Way().steps"
    ]

    @Test("""
        a subscript is no container for a getter in its body that isn't its own: a local variable's, or that of a \
        type in a local type's initial value
        """, arguments: getterBodies)
    func subscriptWithInnerGetter(body: String) throws {
        let subscriptKey = "Lib::Grid::subscript(_: Int) -> Int"

        let report = try Self.mapping(
            files: #"{"filename":"@ROOT@/Sources/Lib/Lib.swift","segments":[]}"#,
            functions: "",
            text: "public struct Grid {\n    public subscript(index: Int) -> Int { \(body) }\n}\n"
        )

        #expect(report.records.count == 2)
        let grid = try #require(report.records.first { $0.key == subscriptKey })
        #expect(grid.reason == CoverageMapper.noData && grid.link == .subscript)
    }
}
