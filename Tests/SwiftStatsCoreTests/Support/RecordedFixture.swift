//
//  RecordedFixture.swift
//  SwiftStatsCoreTests
//
//  The fixtures whose T1 build and index store are recorded (M7b, design
//  §9.1 "Harness"): M7's Index fixture, recorded by
//  `Scripts/record-index-fixture.sh`, and the Coupling fixture, recorded by
//  `Scripts/record-coupling-fixture.sh`. Each names its folder, the folders
//  a copy of it takes, its manifest's name and its recordings in
//  `Recorded/index/`, which hold `IndexFixture`'s placeholders.
//

import Foundation

/// A fixture whose T1 build and index store are recorded.
enum RecordedFixture: Sendable {
    /// M7b's Coupling fixture.
    case coupling
    /// M7's Index fixture.
    case index

    /// `Tests/Fixtures`.
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    /// The fixture's folder.
    var directory: URL {
        switch self {
        case .index:
            Self.fixtures.appendingPathComponent("Index")

        case .coupling:
            Self.fixtures.appendingPathComponent("Coupling")
        }
    }

    /// The fixture's recordings.
    var recordedDirectory: URL {
        directory.appendingPathComponent("Recorded/index")
    }

    /// The folders a copy of the fixture takes: those its targets live in.
    var parts: [String] {
        switch self {
        case .index:
            ["Sources", "Tests"]

        case .coupling:
            ["Plugins", "Sources", "Tests"]
        }
    }

    /// The manifest's name, which names the root package's intermediates
    /// folder (`out/Intermediates.noindex/<name>.build`).
    var manifestName: String {
        switch self {
        case .index:
            "IndexFixture"

        case .coupling:
            "CouplingFixture"
        }
    }

    /// The script that records the fixture.
    var script: String {
        switch self {
        case .index:
            "Scripts/record-index-fixture.sh"

        case .coupling:
            "Scripts/record-coupling-fixture.sh"
        }
    }

    /// The bytes of the fixture's recording `name`.
    func data(_ name: String) throws -> Data {
        try Data(contentsOf: recordedDirectory.appendingPathComponent(name))
    }

    /// The text of the fixture's recording `name`.
    func text(_ name: String) throws -> String {
        try String(contentsOf: recordedDirectory.appendingPathComponent(name), encoding: .utf8)
    }

    /// The text of the fixture's recording `name` with `paths` put back.
    func text(_ name: String, restoring paths: IndexFixture.Paths) throws -> String {
        IndexFixture.restore(try text(name), paths: paths)
    }
}
