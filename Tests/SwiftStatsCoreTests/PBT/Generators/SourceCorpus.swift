//
//  SourceCorpus.swift
//  SwiftStatsCoreTests
//
//  The real Swift files the identity properties edit (design §3, §4.2):
//  every `.swift` file under `Tests/Fixtures/`, the 150 files of
//  fifteen fixture packages (about 95 KB), but for the `Links` package's,
//  whose ten small files hold no kind of source the others lack and would
//  only redraw every count pinned here; and, for the soak only, every file
//  of SwiftStats' own `Sources/` (design D5). A Swift grammar
//  generator was rejected: a corpus of real files plus edits reaches more
//  of the language for far less code. Hidden folders (a fixture's
//  `.build`, made when the suite builds it) are skipped. Each corpus is
//  sorted by size, then by path in code-point order, so a failure shrinks
//  toward the smallest file, and a seed draws the same file on every
//  machine. Each is read once per process, when first used, and shared by
//  every run.
//

import Foundation

/// The Swift files the identity properties edit.
enum SourceCorpus {
    /// The folder this file is in.
    static let generators = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    /// The checkout's root: four folders above `Generators/`.
    static let checkout = generators
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    /// The fixture packages' folder.
    static let fixturesFolder = checkout.appendingPathComponent("Tests/Fixtures")
    /// SwiftStats' own sources' folder.
    static let sourcesFolder = checkout.appendingPathComponent("Sources")

    /// Every Swift file of the fixture packages but `Links`, smallest
    /// first, its path relative to `Tests/Fixtures/`.
    static let fixtures = files(under: fixturesFolder).filter { $0.path.hasPrefix("Links/") == false }

    /// Every Swift file of SwiftStats' own sources, smallest first, its
    /// path relative to `Sources/`; read only by the soak.
    static let ownSources = files(under: sourcesFolder)

    /// Every UTF-8 `.swift` file under `folder`, outside hidden folders,
    /// sorted by size, then by path in code-point order; each path is
    /// relative to `folder`.
    static func files(under folder: URL) -> [CorpusSource] {
        let root = folder.standardizedFileURL.path + "/"
        let found = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        let urls = (found?.allObjects ?? []).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let sources = urls.compactMap { url -> CorpusSource? in
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root), let data = FileManager.default.contents(atPath: path) else {
                return nil
            }
            return CorpusSource(path: String(path.dropFirst(root.count)), bytes: Array(data))
        }
        return sources.sorted { first, second in
            guard first.bytes.count == second.bytes.count else {
                return first.bytes.count < second.bytes.count
            }
            return first.path.utf8.lexicographicallyPrecedes(second.path.utf8)
        }
    }
}
