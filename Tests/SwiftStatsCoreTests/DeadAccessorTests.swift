import Foundation
@testable import SwiftStatsCore
import Testing

/// `borrow` and `mutate` accessors in outskirts' results (M7, design §5.3):
/// outskirts has no kind for them, so it lists each as an unused method
/// even when its property is used. They get a class of their own, cover no
/// record and are counted apart. On the Index fixture's measured records,
/// with hand-written entries, no scan run.
@Suite("Dead borrow and mutate accessors")
struct DeadAccessorTests {
    /// A name inside `summarize(_:)` of the fixture's `Locals.swift`.
    private static let insideFunction = "/Sources/IndexCore/Locals.swift:26:9"
    /// The kind outskirts gives an instance `borrow` or `mutate` accessor.
    private static let method = "function.method.instance"
    /// Eight accessors' USRs, as Swift 6.4.4 writes them: a property's, a
    /// subscript's, a protocol requirement's and static ones.
    private static let accessorUSRs = [
        "s:3Lib3BinV5firstSivb", "s:3Lib3BinV5firstSivz", "s:3Lib3BinVyS2icib", "s:3Lib3BinVyS2iciz",
        "s:3Lib6HolderP4itemSivb", "s:3Lib6HolderP2atS2i_tciz", "s:1a1SV2stSivbZ", "s:1a1SVyS2icizZ"
    ]

    /// An entry of `kind` with the USR `usr`, inside `summarize(_:)`.
    private static func entry(_ fixture: BuildFixture, kind: String, usr: String) -> [String: Any] {
        [
            "accessibility": "internal", "attributes": [String](), "hints": ["unused"], "ids": [usr], "kind": kind,
            "location": fixture.root + insideFunction, "modifiers": [String](), "modules": ["IndexCore"],
            "name": "borrow:x"
        ]
    }

    /// `objects` read as a run's results over `fixture`, the files at
    /// `changed` changed during the scan.
    private static func decoded(
        _ objects: [[String: Any]],
        _ fixture: BuildFixture,
        changed: Set<String> = []
    ) throws -> [PeripheryEntry] {
        let package = try IndexWalkHarness.recordedPackage()
        let context = PeripheryOutput.Context(
            root: fixture.root,
            scratch: fixture.build,
            package: package,
            modules: try BuildSession.moduleMap(of: package),
            files: Dictionary(fixture.measured.files.map { ($0.path, $0.module) }) { first, _ in first },
            changedFiles: changed,
            records: fixture.measured.records,
            localUSRs: []
        )
        return try PeripheryOutput.decode(try PeripheryOutputTests.json(objects), run: .roots, context: context)
    }

    @Test("a borrow or mutate accessor's USR is told from every other kind's")
    func names() {
        let others = [
            "s:3Lib3BinV5firstSivg", "s:3Lib3BinV5firstSivs", "s:3Lib3BinV5firstSivr", "s:3Lib3BinV5firstSivM",
            "s:3Lib3BinV5firstSivp", "s:3Lib3BinVyS2icip", "s:1a1zyyF", "s:1a1SV2ibyyFZ", "s:1a1SV2vbV",
            "c:@F@ib", "vb", "s:", ""
        ]

        #expect(Self.accessorUSRs.allSatisfy(USRKinds.namesBorrowOrMutate))
        #expect(others.contains(where: USRKinds.namesBorrowOrMutate) == false)
    }

    @Test("""
        a borrow or mutate accessor listed as a method is classed accessor, unless its file changed; a function, and \
        an accessor of a kind outskirts knows, stay production code
        """)
    func classes() throws {
        let fixture = try BuildFixture()
        defer { fixture.remove() }
        let accessors = Self.accessorUSRs.map { Self.entry(fixture, kind: Self.method, usr: $0) }
        let kept = [
            Self.entry(fixture, kind: Self.method, usr: "s:1a1SV2ibyyF"),
            Self.entry(fixture, kind: "function.accessor.borrow", usr: "s:3Lib3BinV5firstSivb")
        ]

        let entries = try Self.decoded(accessors + kept, fixture)
        let changed = try Self.decoded(accessors, fixture, changed: ["Sources/IndexCore/Locals.swift"])

        #expect(entries.map(\.entryClass) == accessors.map { _ in .accessor } + [.production, .production])
        #expect(changed.allSatisfy { $0.entryClass == .fileChanged })
    }

    @Test("a listed accessor covers no record and no dead lines, though the function holding it would be covered")
    func coversNothing() throws {
        let fixture = try BuildFixture()
        defer { fixture.remove() }
        let measured = fixture.measured
        let scan = IndexAdapter.Scan(
            root: URL(fileURLWithPath: fixture.root),
            records: measured.records,
            types: measured.types,
            files: measured.files,
            targets: fixture.targets,
            topLevelLines: measured.topLevelLines,
            fileScopedTypes: measured.fileScopedTypes,
            warnings: measured.warnings
        )
        let report = { (usr: String) in
            let entries = try Self.decoded([Self.entry(fixture, kind: Self.method, usr: usr)], fixture)
            let output = PeripheryOutput(version: "3.28.0", retained: [], entries: entries)
            return DeadCodeMapper(scan: scan, index: nil).report(output)
        }

        let accessor = try report("s:3Lib3BinV5firstSivb")
        let function = try report("s:1a1SV1xyyF")

        #expect(accessor.records.isEmpty)
        #expect(accessor.deadLines["roots"]?.values.allSatisfy { $0 == 0 } == true)
        #expect(accessor.dropped["roots"]?.accessor == 1)
        #expect(accessor.declarations.map(\.isUnusedProduction) == [false])
        #expect(function.records.count == 1)
        #expect(function.dropped["roots"]?.accessor == 0)
    }

    @Test("""
        counts stored before accessors, Codable support and marked code were left out read with none, and new ones \
        read back as written
        """)
    func storedCounts() throws {
        let old = #"{"build":1,"fileChanged":2,"local":3,"outsideRoot":4,"test":5,"unscanned":6}"#
        let read = try JSONDecoder().decode(DeadCodeDropped.self, from: Data(old.utf8))
        let new = DeadCodeDropped(
            accessor: 7,
            build: 1,
            coding: 8,
            fileChanged: 2,
            local: 3,
            marked: 9,
            outsideRoot: 4,
            test: 5,
            unscanned: 6
        )

        #expect(read == DeadCodeDropped(
            accessor: 0,
            build: 1,
            coding: 0,
            fileChanged: 2,
            local: 3,
            marked: 0,
            outsideRoot: 4,
            test: 5,
            unscanned: 6
        ))
        #expect(try JSONDecoder().decode(DeadCodeDropped.self, from: try JSONEncoder().encode(new)) == new)
    }
}
