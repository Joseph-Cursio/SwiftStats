@testable import SwiftStatsCore
import Testing

/// The two filters behind the type-edge rows that the recorded fixtures
/// can't tell apart on their own (M7b, design §5.3, §5.4): the member
/// lookup's "a package type or a constructor of one", clause by clause on
/// the Coupling fixture's real occurrences, and the system modules' unit
/// filter on a hand-built snapshot.
extension TypeEdgeMaskTests {
    /// A read unit of `module` (a package target when `isPackage`), its
    /// main file `path`, importing `system` as system modules, of `unitClass`.
    private static func unit(
        _ module: String,
        isPackage: Bool,
        path: String,
        system: [String],
        unitClass: UnitFilter.UnitClass = .kept
    ) -> IndexSnapshot.Unit {
        IndexSnapshot.Unit(
            name: module + "-" + path + ".o",
            unitClass: unitClass,
            module: module,
            isPackageModule: isPackage,
            path: path,
            triple: "arm64-apple-macosx14.0",
            records: [],
            moduleDependencies: system.map { IndexUnitFact.ModuleDependency(module: $0, isSystem: true) }
                + [IndexUnitFact.ModuleDependency(module: "Other", isSystem: false)]
        )
    }

    @Test("""
        the member lookup takes a package type's occurrence and a package type's constructor's, each on its \
        own, and neither a package type's method nor a constructor or type outside the package
        """)
    func namesPackageType() throws {
        let harness = try CouplingHarness(.coupling)
        defer { harness.remove() }
        let ownership = harness.input.ownership
        let held = try #require(harness.input.join.filedOccurrences["Sources/CouplingCore/Bom.swift"])
        // `Shop.Item()` in `lineOne()`'s body: the type and its constructor.
        let call = held.filter { $0.line == 1 && $0.name == "Item" }.map(\.column).max()
        let atCall = held.filter { $0.line == 1 && $0.column == call }
        let type = try #require(atCall.first { $0.kind == IndexSymbolKind.struct })
        let constructor = try #require(atCall.first { $0.kind == IndexSymbolKind.constructor })
        #expect(ownership.types[type.usr] != nil)
        #expect(ownership.types[constructor.usr] == nil && ownership.owner(of: constructor.usr) == type.usr)
        #expect(ReferenceCounting.namesPackageType(type, in: ownership))
        #expect(ReferenceCounting.namesPackageType(constructor, in: ownership))
        let method = try #require(held.first { $0.name == "lineOne()" && $0.kind == IndexSymbolKind.instanceMethod })
        #expect(ownership.owner(of: method.usr) != nil)
        #expect(ReferenceCounting.namesPackageType(method, in: ownership) == false)
        let outside = IndexOccurrenceFact(
            line: constructor.line,
            column: constructor.column,
            roles: constructor.roles,
            usr: SpelledName("s:NotInThePackage"),
            name: constructor.name,
            kind: constructor.kind,
            subkind: constructor.subkind,
            properties: constructor.properties,
            relations: []
        )
        #expect(ReferenceCounting.namesPackageType(outside, in: ownership) == false)
        let equatable = try #require(held.first { $0.name == "Equatable" })
        #expect(ReferenceCounting.namesPackageType(equatable, in: ownership) == false)
    }

    @Test("""
        the system modules come from read units of package targets with a scanned main file: not a \
        dependency's unit, a main file outside the package, left out of the scan or none, or an unread unit
        """)
    func systemModuleUnits() {
        let snapshot = IndexSnapshot(
            units: [
                Self.unit("Lib", isPackage: true, path: "Sources/Lib/A.swift", system: ["Foundation", "Swift"]),
                Self.unit("Lib", isPackage: true, path: "Sources/Lib/B.swift", system: ["Foundation"]),
                Self.unit(
                    "Tool", isPackage: true, path: "Sources/Tool/T.swift", system: ["Darwin"], unitClass: .variant
                ),
                Self.unit("Dep", isPackage: false, path: ".build/checkouts/Dep/D.swift", system: ["Dispatch"]),
                Self.unit("Lib", isPackage: true, path: "/elsewhere/E.swift", system: ["Glibc"]),
                Self.unit("Lib", isPackage: true, path: "", system: ["CoreData"]),
                Self.unit("Lib", isPackage: true, path: "Sources/Lib/Left.swift", system: ["CoreText"]),
                Self.unit("Lib", isPackage: true, path: "Sources/Lib/S.swift", system: ["Combine"], unitClass: .stale)
            ],
            records: []
        )
        let scanned: Set = [
            "Sources/Lib/A.swift", "Sources/Lib/B.swift", "Sources/Lib/S.swift", "Sources/Tool/T.swift"
        ]
        let pairs = TypeEdges.systemModules(of: snapshot, scanned: scanned).map { $0.module + " " + $0.systemModule }
        #expect(pairs == ["Lib Foundation", "Lib Swift", "Tool Darwin"])
    }
}
