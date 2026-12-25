// swift-tools-version: 6.2
import PackageDescription

// The independent checker's SwiftCodeMetrics probe (M7b design §10.2). It is
// built only in scratch copies, never inside the repository, and pins the
// same SwiftCodeMetrics and swift-syntax releases as SwiftStats.
// `Scripts/coverage-check.py` uses its `spans` mode for its parse.
let kPackage = Package(
    name: "coupling-probe",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(
            url: "https://github.com/Joseph-Cursio/SwiftCodeMetrics.git",
            exact: "0.3.2"
        ),
        .package(
            url: "https://github.com/swiftlang/swift-syntax.git",
            exact: "603.0.2"
        )
    ],
    targets: [
        .executableTarget(
            name: "coupling-probe",
            dependencies: [
                .product(name: "SwiftCodeMetrics", package: "SwiftCodeMetrics"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
