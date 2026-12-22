// swift-tools-version: 6.2
import PackageDescription

let kSwiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6)
]

let kPackage = Package(
    name: "SwiftStats",
    platforms: [.macOS(.v14)],
    products: [
        .executable(
            name: "swiftstats",
            targets: ["swiftstats"]
        ),
        .library(
            name: "SwiftStatsCore",
            targets: ["SwiftStatsCore"]
        )
    ],
    dependencies: [
        // Pinned exactly to match SwiftEffectInference, SwiftProjectLint and
        // SwiftInferProperties, so SwiftEffectInference can be linked (PRD D3).
        .package(
            url: "https://github.com/swiftlang/swift-syntax.git",
            exact: "603.0.2"
        ),
        .package(
            url: "https://github.com/apple/swift-argument-parser.git",
            from: "1.5.0"
        ),
        // Complexity (PRD §7.3), shared with SwiftProjectLint; pinned to a release (D3).
        .package(
            url: "https://github.com/Joseph-Cursio/SwiftCodeMetrics.git",
            exact: "0.3.1"
        ),
        // `.swiftstats.yml` (PRD §10.1), as SwiftMutator reads its configuration.
        .package(
            url: "https://github.com/jpsim/Yams.git",
            from: "6.1.0"
        ),
        // The snapshot store (PRD §9, D9).
        .package(
            url: "https://github.com/groue/GRDB.swift.git",
            from: "7.12.0"
        ),
        // Side effects (PRD §7.10), linked in process. Pinned by revision,
        // the one SwiftProjectLint and SwiftInferProperties pin (the package
        // has no tags), so nothing can depend on SwiftStatsCore by version.
        // Keep `EffectInferenceRevision.pinned` equal to it.
        .package(
            url: "https://github.com/Joseph-Cursio/SwiftEffectInference.git",
            revision: "ba3624d754c3c9150c946f66468c2c356be3e7e0"
        ),
        // The index store reader (PRD §6.1, D3), pinned to the tag of the toolchain
        // SwiftStats is built with (swift-6.4.2-RELEASE); only the IndexStore product
        // is linked, never IndexStoreDB (no C++, no LMDB database, no name clash).
        // Keep `IndexStoreReader.pinned` equal to it.
        .package(
            url: "https://github.com/swiftlang/indexstore-db.git",
            revision: "64aa0b26913249c4e7c21d351a215fba02702003"
        ),
        // Property-based tests, for the test target only: nothing that depends
        // on SwiftStatsCore resolves it. `from:` like the other unforced
        // dependencies; 2.1.0 is the first release that fails a property whose
        // body throws (2.0.x ignored the error on Swift 6.2 and later).
        .package(
            url: "https://github.com/x-sheep/swift-property-based.git",
            from: "2.1.0"
        ),
        // The Gherkin runner for the specs in Specs/, for that test target
        // only, so nothing that depends on SwiftStatsCore resolves it. It
        // has no dependencies of its own.
        .package(
            url: "https://github.com/Joseph-Cursio/SwiftGherkin.git",
            from: "0.1.0"
        )
    ],
    targets: [
        .target(
            name: "SwiftStatsCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftCodeMetrics", package: "SwiftCodeMetrics"),
                .product(name: "Yams", package: "Yams"),
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "SwiftEffectInference", package: "SwiftEffectInference"),
                .product(name: "IndexStore", package: "indexstore-db")
            ],
            swiftSettings: kSwiftSettings
        ),
        // SwiftStats' own build identity (PRD §6.2), embedded at build time.
        // Only the executable and the tests depend on it, never
        // SwiftStatsCore, so a package using the library doesn't run the plugin.
        .target(
            name: "SwiftStatsBuildInfo",
            swiftSettings: kSwiftSettings,
            plugins: ["BuildInfoPlugin"]
        ),
        .plugin(
            name: "BuildInfoPlugin",
            capability: .buildTool()
        ),
        .executableTarget(
            name: "swiftstats",
            dependencies: [
                "SwiftStatsCore",
                "SwiftStatsBuildInfo",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: kSwiftSettings
        ),
        .testTarget(
            name: "SwiftStatsCoreTests",
            dependencies: [
                "SwiftStatsCore",
                "SwiftStatsBuildInfo",
                .product(name: "PropertyBased", package: "swift-property-based")
            ],
            swiftSettings: kSwiftSettings
        ),
        // The living documentation: Specs/Features run as tests against
        // SwiftStatsCore. See Specs/README.md.
        .testTarget(
            name: "StatsSpecs",
            dependencies: [
                "SwiftStatsCore",
                .product(name: "Gherkin", package: "SwiftGherkin"),
                .product(name: "GherkinTesting", package: "SwiftGherkin")
            ],
            path: "Specs/StatsSpecs",
            swiftSettings: kSwiftSettings
        )
    ]
)
