// swift-tools-version: 6.0
import PackageDescription

// The coupling fixture (M7b): every case the syntax coupling values and the
// cross-check against the index read, in one package. `CouplingCore` holds
// the edges, cycles, locals, receivers, parameters, shared state, subscripts
// and cohesion cases; `coupling-base` is a dashed library (C99
// `coupling_base`) that `CouplingCore` re-exports; `CouplingUI` imports
// SwiftUI and `CouplingCore` only, and reaches `BaseToken` through the
// re-export; `CouplingExt` extends `CouplingCore`'s types from another
// target; `coupling-tool` has top-level code; `CouplingPlugin` is a
// build-tool plugin no target applies. `Scripts/record-coupling-fixture.sh`
// builds a copy and records what the tools print into `Recorded/index/`.
let package = Package(
    name: "CouplingFixture",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CouplingCore", targets: ["CouplingCore"])
    ],
    targets: [
        .target(name: "coupling-base"),
        .target(name: "CouplingCore", dependencies: ["coupling-base"]),
        .target(name: "CouplingUI", dependencies: ["CouplingCore"]),
        .target(name: "CouplingExt", dependencies: ["CouplingCore"]),
        .executableTarget(name: "coupling-tool", dependencies: ["CouplingCore"]),
        .plugin(name: "CouplingPlugin", capability: .buildTool()),
        .testTarget(name: "CouplingCoreTests", dependencies: ["CouplingCore"])
    ]
)
