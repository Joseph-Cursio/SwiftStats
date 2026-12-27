//
//  UnitFilterPathTests.swift
//  SwiftStatsCoreTests
//
//  `UnitFilter` (M7, design §2.3) on describe paths the Index fixture
//  doesn't have: a target at the package root (`path: "."`) and a source
//  that isn't a clean path, which must match the unit's main file as
//  `TargetResolver` joins them, and a local path dependency nested in the
//  root, whose units are another package's and stay in the store; one whose
//  folder holds the root, whose units under the root are the package's; and the
//  modules of other packages that outskirts scans with the package's own. A
//  source that is a link into a dependency's folder is still the package's,
//  and a package only another one depends on is told by the build's list.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The unit filter's handling of describe paths and local dependencies.
@Suite("Unit filter paths")
struct UnitFilterPathTests {
    /// A one-target package whose target `name` is at `path` with
    /// `sources`, depending on `dependencies`.
    private static func package(
        target name: String,
        path: String,
        sources: [String],
        dependencies: [DescribedDependency]
    ) -> DescribedPackage {
        DescribedPackage(
            name: "Probe",
            targets: [
                DescribedTarget(name: name, type: "executable", moduleType: "SwiftTarget", path: path, sources: sources)
            ],
            dependencies: dependencies
        )
    }

    /// `unit` with another main file and system flag.
    private static func changing(_ unit: IndexUnitFact, mainFile: String, isSystem: Bool) -> IndexUnitFact {
        IndexUnitFact(
            name: unit.name,
            module: unit.module,
            mainFile: mainFile,
            target: unit.target,
            isSystem: isSystem,
            modified: unit.modified,
            records: unit.records,
            moduleDependencies: unit.moduleDependencies
        )
    }

    @Test("a target at the package root and a source with . and .. segments match their units' main files")
    func rootTarget() throws {
        let root = try FilterRoot(files: ["main.swift", "Util.swift"])
        defer { root.remove() }
        let filter = try root.filter(Self.package(
            target: "Tool",
            path: ".",
            sources: ["main.swift", "./Sub/../Util.swift"],
            dependencies: []
        ))
        let units = [
            root.unit("main.o-1", module: "Tool", file: "main.swift"),
            root.unit("Util.o-1", module: "Tool", file: "Util.swift")
        ]

        #expect(filter.classify(units).map(\.unitClass) == [.kept, .kept])
    }

    @Test("units of a local path dependency nested in the root are another package's and the quarantine leaves them")
    func nestedDependency() throws {
        let dependencyFile = "LocalPackages/Foo/Sources/Foo/Foo.swift"
        let root = try FilterRoot(files: ["Sources/App/App.swift", dependencyFile])
        defer { root.remove() }
        let absolute = DescribedDependency(
            identity: "foo",
            type: "fileSystem",
            location: root.path + "/LocalPackages/Foo",
            requirement: nil
        )
        let relative = DescribedDependency(
            identity: "foo",
            type: "fileSystem",
            location: "LocalPackages/./Foo",
            requirement: nil
        )
        let units = [
            root.unit("App.o-1", module: "App", file: "Sources/App/App.swift"),
            root.unit("Foo.o-1", module: "Foo", file: dependencyFile)
        ]
        let store = try root.store(units)

        for dependency in [absolute, relative] {
            let filter = try root.filter(Self.package(
                target: "App",
                path: "Sources/App",
                sources: ["App.swift"],
                dependencies: [dependency]
            ))
            let classed = filter.classify(units)

            #expect(classed.map(\.unitClass) == [.kept, .otherPackage])
            #expect(try filter.quarantine(classed).isEmpty)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: store).sorted() == ["App.o-1", "Foo.o-1"])
    }

    @Test("""
        when a local path dependency's folder holds the root, files under the root are the package's, but for those \
        of a dependency nested in it, and the dependency's own files are another package's
        """, arguments: ["..", "@PARENT@", "../.."])
    func enclosingDependency(location: String) throws {
        let folder = try FilterRoot(files: [
            "Top/Parent/Sources/Kit/Kit.swift", "Top/Parent/Child/Sources/App/App.swift",
            "Top/Parent/Child/Local/Sources/Foo/Foo.swift", "Top/Parent/ChildTwo/Two.swift"
        ])
        defer { folder.remove() }
        let parent = folder.path + "/Top/Parent"
        let root = parent + "/Child"
        let dependencies = [location.replacingOccurrences(of: "@PARENT@", with: parent), "Local"].map { path in
            DescribedDependency(identity: path, type: "fileSystem", location: path, requirement: nil)
        }
        let units = [
            folder.unit("App.o-1", module: "App", file: "Top/Parent/Child/Sources/App/App.swift"),
            folder.unit("Foo.o-1", module: "Foo", file: "Top/Parent/Child/Local/Sources/Foo/Foo.swift"),
            folder.unit("Gone.o-1", module: "App", file: "Top/Parent/Child/Sources/App/Gone.swift"),
            folder.unit("Kit.o-1", module: "Kit", file: "Top/Parent/Sources/Kit/Kit.swift"),
            folder.unit("Two.o-1", module: "Two", file: "Top/Parent/ChildTwo/Two.swift")
        ]
        let filter = try UnitFilter(
            root: root,
            scratch: root + "/.swiftstats/index-build",
            package: Self.package(
                target: "App",
                path: "Sources/App",
                sources: ["App.swift"],
                dependencies: dependencies
            )
        )
        let classed = filter.classify(units)

        #expect(classed.map(\.unitClass) == [.kept, .otherPackage, .stale, .otherPackage, .otherPackage])
        #expect(filter.dependencyModules(classed) == ["Foo", "Kit", "Two"])
    }

    @Test("""
        the modules outskirts scans with the package's own are those of other packages' units with a main file that \
        exists outside the build directory, nested in the root or beside it, each once in code point order; not a \
        checkout's, a file's that is gone, a unit's without a module or a main file, or a system unit's, and never \
        one of the package's own modules, whose C99 name isn't its target's
        """)
    func dependencyModules() throws {
        let root = try FilterRoot(files: [
            "Shop/Sources/App/App.swift", "Shop/Sources/App/Old.swift", "Shop/Packages/Inner/Inner.swift",
            "Shop/.swiftstats/index-build/checkouts/Far/Far.swift", "Base/One.swift", "Base/Two.swift", "Base/c.c",
            "Base/System.swift", "Shop/.swiftstats/index-build-2/Near.swift"
        ])
        defer { root.remove() }
        let shop = root.path + "/Shop"
        let package = Self.package(
            target: "my-app",
            path: "Sources/App",
            sources: ["App.swift"],
            dependencies: ["Packages/Inner", "../Base"].map { location in
                DescribedDependency(identity: location, type: "fileSystem", location: location, requirement: nil)
            }
        )
        let filter = try UnitFilter(root: shop, scratch: shop + "/.swiftstats/index-build", package: package)
        let header = root.unit("module.pcm-1", module: "CBits", file: "Base/c.c")
        let system = root.unit("System.o-1", module: "System", file: "Base/System.swift")
        let units = [
            root.unit("App.o-1", module: "my_app", file: "Shop/Sources/App/App.swift"),
            root.unit("Old.o-1", module: "Former", file: "Shop/Sources/App/Old.swift"),
            root.unit("Inner.o-1", module: "Inner", file: "Shop/Packages/Inner/Inner.swift"),
            root.unit("Far.o-1", module: "Far", file: "Shop/.swiftstats/index-build/checkouts/Far/Far.swift"),
            root.unit("Near.o-1", module: "Near", file: "Shop/.swiftstats/index-build-2/Near.swift"),
            root.unit("Two.o-1", module: "base_kit", file: "Base/Two.swift"),
            root.unit("One.o-1", module: "base_kit", file: "Base/One.swift"),
            root.unit("Gone.o-1", module: "Gone", file: "Base/Gone.swift"),
            root.unit("c.o-1", module: "", file: "Base/c.c"),
            root.unit("AppCopy.o-1", module: "my_app", file: "Base/One.swift"),
            Self.changing(header, mainFile: "", isSystem: false),
            Self.changing(system, mainFile: system.mainFile, isSystem: true)
        ]
        let classed = filter.classify(units)
        let source = FilterRoot.UnitsOnly(units: units)

        #expect(filter.dependencyModules(classed) == ["Inner", "Near", "base_kit"])
        #expect(filter.dependencyModules(try IndexWalk.walk(source, filter: filter)) == ["Inner", "Near", "base_kit"])
    }

    @Test("""
        a source that is a link into a local path dependency's folder is the package's, and that dependency's \
        compile of the same file is its own
        """, arguments: ["..", "../Shared"])
    func linkedIntoDependency(location: String) throws {
        let folder = try FilterRoot(files: ["Child/Sources/App/App.swift", "Shared/Shared.swift"])
        defer { folder.remove() }
        let root = folder.path + "/Child"
        try FileManager.default.createSymbolicLink(
            atPath: root + "/Sources/App/Linked.swift",
            withDestinationPath: "../../../Shared/Shared.swift"
        )
        let filter = try UnitFilter(
            root: root,
            scratch: root + "/.swiftstats/index-build",
            package: Self.package(
                target: "App",
                path: "Sources/App",
                sources: ["App.swift", "Linked.swift"],
                dependencies: [
                    DescribedDependency(identity: "kit", type: "fileSystem", location: location, requirement: nil)
                ]
            )
        )
        let units = [
            folder.unit("App.o-1", module: "App", file: "Child/Sources/App/App.swift"),
            folder.unit("Linked.o-1", module: "App", file: "Shared/Shared.swift"),
            folder.unit("Shared.o-1", module: "Kit", file: "Shared/Shared.swift")
        ]
        let classed = filter.classify(units)

        #expect(classed.map(\.unitClass) == [.kept, .kept, .otherPackage])
        #expect(filter.packagePath(of: units[1].mainFile, module: "App") == "Sources/App/Linked.swift")
        #expect(filter.dependencyModules(classed) == ["Kit"])
    }

    @Test("""
        units of a local package in the root that only another package depends on are that package's, by the \
        packages the last build compiled, and the quarantine leaves them; the package's own of a module it no \
        longer has are left over, though a product or that other package has a module of the name, and so are \
        those of a target it has for a file that is now in that other package's folder
        """)
    func indirectDependency() throws {
        let files = [
            "Sources/App/App.swift", "Packages/Mid/Sources/Mid/Mid.swift", "Packages/Low/Sources/Low/Low.swift",
            "Packages/Low/Sources/CLow/low.c"
        ]
        let root = try FilterRoot(files: files)
        defer { root.remove() }
        let package = Self.package(
            target: "App",
            path: "Sources/App",
            sources: ["App.swift"],
            dependencies: [
                DescribedDependency(identity: "mid", type: "fileSystem", location: "Packages/Mid", requirement: nil)
            ]
        )
        let units = [
            root.unit("App.o-1", module: "App", file: files[0]),
            root.unit("App.o-2", module: "Low", file: files[0]),
            root.unit("App.o-3", module: "Product", file: files[0]),
            root.unit("Low.o-1", module: "Low", file: files[2]),
            root.unit("Mid.o-1", module: "Mid", file: files[1]),
            root.unit("low.o-1", module: "", file: files[3]),
            root.unit("moved.o-1", module: "App", file: files[2])
        ]
        _ = try root.store(units)

        #expect(
            try root.filter(package).classify(units).map(\.unitClass)
                == [.kept, .otherModule, .otherModule, .otherModule, .otherPackage, .otherModule, .stale]
        )
        try BuildHarness.list(
            [
                NestedPackages.Package(name: "Probe", path: root.path),
                NestedPackages.Package(name: "Mid", path: root.path + "/Packages/Mid"),
                NestedPackages.Package(name: "Low", path: root.path + "/Packages/Low"),
                NestedPackages.Package(name: "Remote", path: root.build + "/checkouts/Remote")
            ],
            root: URL(fileURLWithPath: root.path)
        )
        let filter = try root.filter(package)
        let classed = filter.classify(units)
        #expect(filter.dependencyRoots == [root.path + "/Packages/Low", root.path + "/Packages/Mid"])
        #expect(
            classed.map(\.unitClass)
                == [.kept, .otherModule, .otherModule, .otherPackage, .otherPackage, .otherPackage, .stale]
        )
        #expect(filter.dependencyModules(classed) == ["Low", "Mid"])
        #expect(try filter.quarantine(classed) == ["App.o-2", "App.o-3", "moved.o-1"])
    }
}
