@testable import SwiftStatsCore
import Testing

/// Joining SwiftCodeMetrics' scores onto records (PRD §7.3), through the
/// syntax walk and its join (M7b step 2b).
@Suite("Complexity scorer")
struct ComplexityScorerTests {
    /// Records and scores for `source`, as one production file.
    private static func score(_ source: String) -> (records: [FunctionRecord], warnings: [ScanWarning]) {
        let inputs = SyntaxWalkHarness.single(source)
        let syntax = inputs.walk(.parallel, table: .located)
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        let joined = SyntaxRecordJoin.join(CollectorHarness.collect(source), syntax: syntax, files: files)
        return (joined.records, joined.warnings + syntax.warnings)
    }

    @Test("records get their scores; a subscript with accessors is scored through them")
    func joins() {
        let (records, warnings) = Self.score("""
        struct Grid {
            func pick(_ flag: Bool) -> Int { flag ? 1 : 0 }
            subscript(row: Int) -> Int {
                get { row > 0 ? row : 0 }
                set {}
            }
        }
        """)

        #expect(records.map(\.complexity?.decisionCount) == [1, nil, 1, 0])
        #expect(warnings.isEmpty)
    }

    @Test("a score inside a macro's arguments, which has no record, is reported")
    func macroArguments() {
        let (records, warnings) = Self.score("""
        func check(_ flag: Bool) {
            #expect(throws: Never.self) {
                func helper() { if flag { return } }
                helper()
            }
        }
        """)

        #expect(records.count == 1)
        let expected = "complexity of helper() at line 3 (inside a macro's arguments?) joins no record"
        #expect(warnings.map(\.message) == [expected])
    }

    @Test("a result builder hint names the attribute, or the opaque result's protocol")
    func resultBuilders() {
        let (records, warnings) = Self.score("""
        import SwiftUI
        struct Card: View {
            @ViewBuilder
            func badge(_ flag: Bool) -> some View {
                if flag { Text("on") }
            }
            var body: some View { Text("card") }
        }
        """)

        #expect(records.map(\.complexity?.resultBuilder) == ["ViewBuilder", "View"])
        #expect(warnings.isEmpty)
    }
}
