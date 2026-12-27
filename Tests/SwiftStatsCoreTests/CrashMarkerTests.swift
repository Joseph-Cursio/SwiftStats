//
//  CrashMarkerTests.swift
//  SwiftStatsCoreTests
//
//  Where a file's crash markers are, and which of them ran by the code
//  regions holding them (PRD §7.8).
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Finding crash markers and the regions they are in.
@Suite("Crash markers")
struct CrashMarkerTests {
    /// A mapped line that ran, holding a region that didn't.
    private static let partlyRun = CoverageLineIterator.Line(line: 1, executionCount: 2, partlyRun: true)

    /// The crash markers of the file whose bytes are `text`, each as its
    /// rule, SwiftProjectLint's line and where its `!` is.
    private static func markers(_ text: String) throws -> [String] {
        let file = try #require(SourceDecoding.parsedFile(Data(text.utf8), path: "Sources/Lib/Lib.swift"))
        return CrashMarkerPositions.markers(of: file, module: "Lib", getters: [:]).map { marker in
            "\(marker.rule) \(marker.line) \(marker.position.line):\(marker.position.column)"
        }
    }

    /// A marker of `rule` on line 1 whose `!` is at `column`, on `basis`.
    private static func marker(
        _ rule: String,
        _ column: Int,
        basis: MarkerBasis
    ) -> CrashMarkerPositions.Marker {
        CrashMarkerPositions.Marker(
            rule: rule,
            line: 1,
            position: SourcePosition(line: 1, column: column),
            basis: basis,
            own: [],
            path: .unknown,
            value: nil,
            isInClosure: false
        )
    }

    /// A marker of `rule` at `column` of line 1 that ran if its region did.
    private static func marker(_ rule: String, _ column: Int) -> CrashMarkerPositions.Marker {
        marker(rule, column, basis: .region)
    }

    /// The marker lines of `markers` on `line`, in code whose `regions` lie
    /// on line 1, each as its columns and count; as `rule` with how many
    /// didn't run, have no count and are unsure, of how many.
    private static func lines(
        _ markers: [CrashMarkerPositions.Marker],
        _ regions: [(columns: Range<Int>, count: Int64)],
        on line: CoverageLineIterator.Line
    ) -> [String] {
        let entries = regions.map { region in
            CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(region.columns, region.count))
        }
        return CoverageMarkerLines.lines(of: markers, regions: CoverageFileRegions(entries), lines: [line])
            .map { "\($0.rule) \($0.unrun),\($0.uncounted),\($0.unsure)/\($0.total)" }
    }

    @Test("force unwraps, try! and as! are found at their !, and nothing else that has one is")
    func kinds() throws {
        let source = """
            let a = b!
            let c = try! d()
            let e = f as! G
            var h: Int!
            let i = !j && k != l
            let m = try? n()
            let o = p as? Q
            let r = "\\(s!)"
            // t!
            """

        #expect(try Self.markers(source) == [
            "forceUnwrap 1 1:10", "forceTry 2 2:12", "forceCast 3 3:13", "forceUnwrap 8 8:13"
        ])
    }

    @Test("several on one line are each found, one inside another included")
    func several() throws {
        #expect(try Self.markers("let a = (try! b!.c()!)[d as! Int]").sorted() == [
            "forceCast 1 1:28", "forceTry 1 1:13", "forceUnwrap 1 1:16", "forceUnwrap 1 1:21"
        ])
    }

    @Test("one written over several lines is listed on the line its expression starts, a cast on its as's")
    func multiline() throws {
        #expect(try Self.markers("""
            let a = b
                .c()
                .d!
            let e = f
                as! G
            """) == ["forceUnwrap 1 3:7", "forceCast 5 5:7"])
    }

    @Test("columns are the compiler's: bytes, a byte order mark's counted")
    func columns() throws {
        #expect(try Self.markers("let é = b!") == ["forceUnwrap 1 1:11"])
        #expect(try Self.markers("\u{FEFF}let a = b!") == ["forceUnwrap 1 1:13"])
    }

    @Test("a marker ran when the innermost region holding it did, the region's first column in and its end out")
    func innermost() {
        let regions = [(1..<30, Int64(2)), (10..<20, 0)]

        #expect(Self.lines([Self.marker("forceTry", 9)], regions, on: Self.partlyRun) == ["forceTry 0,0,0/1"])
        #expect(Self.lines([Self.marker("forceTry", 10)], regions, on: Self.partlyRun) == ["forceTry 1,0,0/1"])
        #expect(Self.lines([Self.marker("forceTry", 19)], regions, on: Self.partlyRun) == ["forceTry 1,0,0/1"])
        #expect(Self.lines([Self.marker("forceTry", 20)], regions, on: Self.partlyRun) == ["forceTry 0,0,0/1"])
        // Whatever order the export lists them in, and where both start at
        // one place or end at one.
        let marker = [Self.marker("forceTry", 12)]
        #expect(Self.lines(marker, regions.reversed(), on: Self.partlyRun) == ["forceTry 1,0,0/1"])
        for outer in [10..<30, 1..<20] {
            #expect(Self.lines(marker, [(outer, 2), (10..<20, 0)], on: Self.partlyRun) == ["forceTry 1,0,0/1"])
            #expect(Self.lines(marker, [(10..<20, 0), (outer, 2)], on: Self.partlyRun) == ["forceTry 1,0,0/1"])
        }
    }

    @Test("of regions with one range, the one declared inside the other says; else the one that ran more does")
    func sharedRange() {
        let count = { (entries: [(name: String, count: Int64)]) in
            CoverageFileRegions(entries.map { entry in
                CoverageFileRegions.Entry(name: entry.name, region: RegionFixture.region(5..<9, entry.count))
            })
            .count(at: SourcePosition(line: 1, column: 6))
        }

        // A stored property's initial value, and the closure that is all of it.
        #expect(count([("$s1P1DV1cvpfi", 3), ("$s1P1DV1cvpfiSiycfU_", 0)]) == 0)
        #expect(count([("$s1P1DV1cvpfiSiycfU_", 0), ("$s1P1DV1cvpfi", 3)]) == 0)
        #expect(count([("$s1P3oneyyF", 0), ("$s1P3twoyyF", 3)]) == 3)
        #expect(count([("$s1P3oneyyF", 3), ("$s1P3oneyyF", 0)]) == 3)
        #expect(count([]) == nil)
    }

    @Test("only code regions count, each in the file it lies in")
    func fileRegions() {
        let function = CoverageExportFunction(
            name: "$s3Lib",
            count: 1,
            filenames: ["a", "b"],
            regions: [
                RegionFixture.region(1..<9, 4),
                RegionFixture.region(3..<5, 0, kind: CoverageRegion.skippedKind),
                RegionFixture.region(2..<8, 7, fileID: 1),
                RegionFixture.region(2..<8, 7, fileID: 2)
            ]
        )
        let regions = CoverageFileRegions.byFile([function])

        #expect(regions["a"]?.count(at: SourcePosition(line: 1, column: 3)) == 4)
        #expect(regions["b"]?.count(at: SourcePosition(line: 1, column: 3)) == 7)
        #expect(regions["b"]?.count(at: SourcePosition(line: 1, column: 1)) == nil)
        #expect(regions.count == 2)
    }

    @Test("markers of one rule on a line are counted together, those of another apart, by rule")
    func grouping() {
        let markers = [Self.marker("forceUnwrap", 5), Self.marker("forceUnwrap", 12), Self.marker("forceCast", 14)]

        #expect(Self.lines(markers, [(1..<30, 2), (10..<30, 0)], on: Self.partlyRun) == [
            "forceCast 1,0,0/1", "forceUnwrap 1,0,0/2"
        ])
    }

    @Test("a line that ran or didn't run whole is listed only for a marker its count doesn't fit")
    func wholeLines() {
        let whole = CoverageLineIterator.Line(line: 1, executionCount: 2, partlyRun: false)
        let unrun = CoverageLineIterator.Line(line: 1, executionCount: 0, partlyRun: false)
        let marker = [Self.marker("forceTry", 12)]

        #expect(Self.lines(marker, [(1..<30, 2)], on: whole).isEmpty)
        #expect(Self.lines(marker, [(1..<30, 2), (10..<30, 0)], on: whole) == ["forceTry 1,0,0/1"])
        #expect(Self.lines(marker, [(1..<30, 0)], on: unrun).isEmpty)
        #expect(Self.lines(marker, [(1..<30, 0), (10..<30, 2)], on: unrun) == ["forceTry 0,0,0/1"])
        // A line no region maps.
        let regions = CoverageFileRegions([])
        #expect(CoverageMarkerLines.lines(of: marker, regions: regions, lines: []).isEmpty)
    }

    @Test("a marker in a closure, a default argument or a static property has no count of a region around that")
    func value() {
        let markers = [false, true].map { isInClosure in
            CrashMarkerPositions.Marker(
                rule: "forceTry",
                line: 1,
                position: SourcePosition(line: 1, column: 12),
                basis: .region,
                own: [],
                path: .unknown,
                value: SourcePosition(line: 1, column: 8),
                isInClosure: isInClosure
            )
        }

        for marker in markers {
            #expect(Self.lines([marker], [(1..<30, 2)], on: Self.partlyRun) == ["forceTry 0,1,0/1"])
            #expect(Self.lines([marker], [(1..<30, 2), (8..<20, 0)], on: Self.partlyRun) == ["forceTry 1,0,0/1"])
            #expect(Self.lines([marker], [(1..<30, 0), (10..<20, 1)], on: Self.partlyRun) == ["forceTry 0,0,0/1"])
        }
        // Only a closure needs what is around it to run.
        let unrun = markers.map { Self.lines([$0], [(1..<30, 0), (7..<20, 0)], on: Self.partlyRun) }
        #expect(unrun == [["forceTry 0,1,0/1"], ["forceTry 1,0,0/1"]])
    }

    @Test("a closure, a default argument or a static property starts what a region around says nothing of", arguments: [
        ("func f() { func g(_ a: Int = b!) { } }", 28),
        ("func f() { struct A { init(_ a: Int = b!) { } } }", 37),
        ("func f() { struct A { subscript(_ a: Int = b!) -> Int { 1 } } }", 42),
        ("func f() { enum A { case b(Int = c!) } }", 32),
        ("func f() { struct A { static let b = c! } }", 23),
        ("func f() { struct A { static var b = c ? d : e! } }", 23),
        ("func f() { struct A { static var b = if c { d! } else { e } } }", 23),
        ("func f() { struct A { @B(c!) static var d = 1 } }", 23),
        ("func f() { struct A { let b = c! } }", nil),
        ("func f() { struct A { lazy var b = c! } }", nil),
        ("func f() { struct A { static let b = { c! }() } }", 38),
        ("func f() { a { b! } }", 14),
        ("func f() { a { func g(_ a: Int = b!) { } } }", 32),
        ("func f() { a { var b: Int { c! } } }", nil),
        ("func f() { struct A { static var b: Int { c! } } }", nil),
        ("func f() { struct A { static func b() { c! } } }", nil),
        ("func f() { func g(_ a: () -> Int = { b! }) { } }", 36),
        ("func f() { func g(_ a: Int = 1) { b! } }", nil),
        ("func f() { var a = b! }", nil)
    ] as [(String, Int?)])
    func valueStart(code: String, column: Int?) throws {
        let file = try #require(SourceDecoding.parsedFile(Data(code.utf8), path: "Sources/Lib/Lib.swift"))
        let markers = CrashMarkerPositions.markers(of: file, module: "Lib", getters: [:])

        #expect(markers.map { $0.value?.column } == [column])
    }

    @Test("a count worked out as below 0, which reads as the largest, says nothing of a marker")
    func saturated() throws {
        let markers = [Self.marker("forceTry", 12)]
        #expect(Self.lines(markers, [(1..<30, 2), (10..<30, Int64.max)], on: Self.partlyRun) == ["forceTry 0,0,1/1"])
        // Not on a line that such a count alone gives, either.
        let line = CoverageLineIterator.Line(line: 1, executionCount: Int64.max, partlyRun: false)
        #expect(Self.lines(markers, [(1..<30, Int64.max)], on: line) == ["forceTry 0,0,1/1"])
        // Nor in code with a counter of its own.
        let file = try #require(SourceDecoding.parsedFile(Data("let a = b ?? c!".utf8), path: "Sources/Lib/Lib.swift"))
        let own = CrashMarkerPositions.markers(of: file, module: "Lib", getters: [:])
        #expect(Self.lines(own, [(1..<30, 2), (14..<16, Int64.max)], on: line) == ["forceUnwrap 0,0,1/1"])
        #expect(Self.lines(own, [(1..<30, 2), (14..<16, 2)], on: line).isEmpty)
    }

    @Test("a marker in no region has no count")
    func uncounted() {
        let markers = [Self.marker("forceTry", 5), Self.marker("forceTry", 12)]

        #expect(Self.lines(markers, [(1..<8, 0)], on: Self.partlyRun) == ["forceTry 1,1,0/2"])
        #expect(Self.lines(markers, [(10..<20, 2)], on: Self.partlyRun) == ["forceTry 0,1,0/2"])
    }

    @Test("""
        a marker its region doesn't decide is unsure when the region ran, and one in a case's label when the \
        switch did
        """)
    func unsure() {
        let part = [Self.marker("forceTry", 12, basis: .part)]
        #expect(Self.lines(part, [(1..<30, 2)], on: Self.partlyRun) == ["forceTry 0,0,1/1"])
        #expect(Self.lines(part, [(1..<30, 0)], on: Self.partlyRun) == ["forceTry 1,0,0/1"])

        let label = [Self.marker("forceTry", 12, basis: .label(SourcePosition(line: 1, column: 2)))]
        #expect(Self.lines(label, [(1..<30, 2), (10..<30, 0)], on: Self.partlyRun) == ["forceTry 0,0,1/1"])
        #expect(Self.lines(label, [(1..<30, 0), (10..<30, 0)], on: Self.partlyRun) == ["forceTry 1,0,0/1"])
    }
}
