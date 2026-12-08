//
//  DependencyOrderTests.swift
//  SwiftStatsCoreTests
//
//  Dependency identities listed in NFC by their bytes (decided
//  2026-12-08): the declared dependencies, `Package.resolved`'s pins and
//  the resolved graph with each package's own dependencies. A path
//  dependency's identity is its folder's name, so it needn't be ASCII.
//  Each example lists both `NFCPairs` pairs both ways round and compares
//  UTF-8 bytes; `String <` gets both pairs wrong, so each fails with its
//  sort reverted.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Dependency identities, in NFC.
@Suite("Dependency orders in NFC")
struct DependencyOrderTests {
    /// The prefix of the graph's second level of identities, which keeps
    /// the pair's order since the texts differ only after it.
    private static let leafPrefix = "x-"

    /// A `show-dependencies` node of `identity` holding `children`.
    private static func node(_ identity: String, _ children: [String]) -> String {
        """
        {"identity": "\(identity)", "name": "\(identity)", "url": "https://example.com/\(identity).git",
         "version": "1.0.0", "path": "/tmp/\(identity)", "traits": [],
         "dependencies": [\(children.joined(separator: ","))]}
        """
    }

    @Test("declared dependencies list by identity in NFC bytes, whatever order describe gives them in")
    func direct() throws {
        let scanner = PackageScanner(tools: .nowhere)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Absent-\(UUID().uuidString)")
        for listing in M4OrderTests.listings {
            let ordered = M4OrderTests.bytes([listing.first, listing.second])
            for listed in listing.listed {
                let entries = listed.map { identity in
                    #"{"identity": "\#(identity)", "type": "fileSystem", "path": "/work/\#(identity)"}"#
                }
                let describe = #"{"name": "P", "targets": [], "dependencies": [\#(entries.joined(separator: ","))]}"#
                let package = try JSONDecoder().decode(DescribedPackage.self, from: Data(describe.utf8))

                let scan = scanner.dependencies(of: package, root: root, configuration: SwiftStatsConfiguration())

                #expect(M4OrderTests.bytes(scan.report.direct.map(\.identity)) == ordered)
            }
        }
    }

    @Test("Package.resolved's pins list by identity in NFC bytes, in every format")
    func pins() throws {
        for listing in M4OrderTests.listings {
            let ordered = M4OrderTests.bytes([listing.first, listing.second])
            for listed in listing.listed {
                let current = listed.map { identity in
                    """
                    {"identity": "\(identity)", "kind": "remoteSourceControl", \
                    "location": "https://example.com/\(identity).git", "state": {"revision": "a27b"}}
                    """
                }
                let legacy = listed.map { identity in
                    """
                    {"package": "P", "repositoryURL": "https://example.com/\(identity).git", \
                    "state": {"branch": null, "revision": "0a5b", "version": null}}
                    """
                }
                let currentFile = #"{"pins": [\#(current.joined(separator: ","))], "version": 3}"#
                let legacyFile = #"{"object": {"pins": [\#(legacy.joined(separator: ","))]}, "version": 1}"#

                let fromCurrent = try PackageResolvedReader.pins(in: Data(currentFile.utf8))
                let fromLegacy = try PackageResolvedReader.pins(in: Data(legacyFile.utf8))

                #expect(M4OrderTests.bytes(fromCurrent.map(\.identity)) == ordered)
                #expect(M4OrderTests.bytes(fromLegacy.map(\.identity)) == ordered)
            }
        }
    }

    @Test("the resolved graph lists packages and each one's dependencies by identity in NFC bytes")
    func graph() throws {
        for listing in M4OrderTests.listings {
            let ordered = M4OrderTests.bytes([listing.first, listing.second])
            let leaves = [listing.first, listing.second].map { Self.leafPrefix + $0 }
            for listed in listing.listed {
                let children = listed.map { Self.node(Self.leafPrefix + $0, []) }
                let tree = Self.node("root", listed.map { Self.node($0, children) })
                let root = try DependencyGraphAdapter.decode(Data(tree.utf8))

                let graph = DependencyGraphAdapter.flatten(root, direct: Set(listed))

                let direct = graph.filter(\.direct)
                #expect(M4OrderTests.bytes(direct.map(\.identity)) == ordered)
                #expect(M4OrderTests.bytes(graph.filter { $0.direct == false }.map(\.identity))
                    == M4OrderTests.bytes(leaves))
                for package in direct {
                    #expect(M4OrderTests.bytes(package.dependencies) == M4OrderTests.bytes(leaves))
                }
            }
        }
    }
}
