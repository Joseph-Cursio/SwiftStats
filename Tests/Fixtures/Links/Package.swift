// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LinksFixture",
    targets: [
        .target(name: "Kit"),
        .testTarget(name: "KitTests", dependencies: ["Kit"]),
        .testTarget(name: "OtherTests", dependencies: ["Kit"])
    ]
)
