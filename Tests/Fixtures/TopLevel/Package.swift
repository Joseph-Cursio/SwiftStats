// swift-tools-version: 6.0
// A fixture for the identity properties' source corpus (design §3): one
// executable whose `main.swift` mixes every kind of file-scope statement
// with declarations between them, so P4.5's literal draws reach each kind
// the collector's top-level statement walk treats apart. Nothing scans or
// builds it; it builds as it stands.
import PackageDescription

let package = Package(
    name: "TopLevel",
    targets: [
        .executableTarget(name: "TopLevel")
    ]
)
