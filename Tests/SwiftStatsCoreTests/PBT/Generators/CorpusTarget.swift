//
//  CorpusTarget.swift
//  SwiftStatsCoreTests
//
//  The files of one target of the source corpus, for P4.10 (design §4.2):
//  a fixture package's folder under `Sources/` or `Tests/` (the first
//  such component of a file's path, and the folder after it), or the
//  file alone when its path has none (a manifest). A target under a
//  `Tests` component is a test target. Its files are in path order, as a
//  package lists them.
//

import Testing

/// The files of one target of a corpus.
struct CorpusTarget: Sendable, CustomTestStringConvertible {
    /// The path components that hold targets.
    static let targetFolders: Set<Substring> = ["Sources", "Tests"]
    /// How many components a target's folder takes: `Sources` or `Tests`,
    /// then the target's own.
    static let folderDepth = 2

    /// The target's folder, relative to the corpus folder, or the file's
    /// path when it is in none.
    let name: String
    /// Whether the target is a test target.
    let isTestTarget: Bool
    /// The target's files, in path order.
    let files: [CorpusSource]

    /// The target's folder, which names it in a report.
    var testDescription: String {
        name
    }

    /// The targets of `corpus`, in name order.
    static func targets(of corpus: [CorpusSource]) -> [Self] {
        let grouped = Dictionary(grouping: corpus) { name(of: $0.path) }
        return grouped.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map { folder in
            let sorted = (grouped[folder] ?? []).sorted { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }
            return Self(name: folder, isTestTarget: folder.split(separator: "/").contains("Tests"), files: sorted)
        }
    }

    /// The target folder of the file at `path`: its components up to the
    /// first `Sources` or `Tests` and the one after it, or `path` itself.
    static func name(of path: String) -> String {
        let components = path.split(separator: "/")
        guard let folder = components.firstIndex(where: targetFolders.contains),
              folder + Self.folderDepth < components.count else {
            return path
        }
        return components[...(folder + 1)].joined(separator: "/")
    }
}
