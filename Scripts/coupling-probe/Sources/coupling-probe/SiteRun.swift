//
//  SiteRun.swift
//  coupling-probe
//
//  The sites mode: reads the request, parses each file with the probe's
//  own `SourceFile` (byte order mark taken off and remembered), and
//  classifies its mentions with `SiteClassifier`.
//

import Foundation

/// One run of the sites mode.
struct SiteRun {
    /// The command line.
    let options: SiteOptions

    /// The answers for every requested file.
    func output() throws -> SiteOutput {
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: options.requestPath))
        } catch {
            throw ProbeFailure(message: "the request \(options.requestPath) doesn't read: \(error)")
        }
        let request: SiteRequest
        do {
            request = try JSONDecoder().decode(SiteRequest.self, from: data)
        } catch {
            throw ProbeFailure(message: "the request \(options.requestPath) doesn't decode: \(error)")
        }
        let root = URL(fileURLWithPath: request.root)
        return SiteOutput(files: request.files.map { classify($0, root: root) })
    }

    /// One file's answers.
    private func classify(_ file: SiteRequestFile, root: URL) -> SiteFileOutput {
        let source = SourceFile(path: file.path, root: root)
        guard let tree = source.tree else {
            return SiteFileOutput(
                path: file.path,
                readable: false,
                byteOrderMark: source.hasByteOrderMark,
                sites: file.mentions.map { SiteAnswer(mention: $0, site: nil) }
            )
        }
        let classifier = SiteClassifier(
            tree: tree,
            byteOrderMark: source.hasByteOrderMark,
            qualifiers: Set(file.qualifiers),
            cases: Set(file.cases)
        )
        return SiteFileOutput(
            path: file.path,
            readable: true,
            byteOrderMark: source.hasByteOrderMark,
            sites: file.mentions.map { SiteAnswer(mention: $0, site: classifier.site(of: $0)) }
        )
    }
}
