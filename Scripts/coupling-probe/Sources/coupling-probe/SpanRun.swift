//
//  SpanRun.swift
//  coupling-probe
//
//  The spans mode: reads the request, parses each file with the probe's
//  own `SourceFile`, and lists its spans with `SpanVisitor`. It is
//  `Scripts/coverage-check.py`'s only parse of the source.
//

import Foundation
import SwiftSyntax

/// One run of the spans mode.
struct SpanRun {
    /// The command line.
    let options: SiteOptions

    /// The spans of every requested file.
    func output() throws -> SpanOutput {
        let request: SpanRequest
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: options.requestPath))
            request = try JSONDecoder().decode(SpanRequest.self, from: data)
        } catch {
            throw ProbeFailure(message: "the request \(options.requestPath) doesn't read: \(error)")
        }
        let root = URL(fileURLWithPath: request.root)
        return SpanOutput(files: request.files.map { spans(of: $0, root: root) })
    }

    /// One file's spans.
    private func spans(of path: String, root: URL) -> SpanFileOutput {
        let source = SourceFile(path: path, root: root)
        guard let tree = source.tree else {
            return SpanFileOutput(path: path, readable: false, spans: [])
        }
        let visitor = SpanVisitor(places: SpanPlaces(tree: tree, byteOrderMark: source.hasByteOrderMark))
        visitor.walk(tree)
        return SpanFileOutput(path: path, readable: true, spans: visitor.spans)
    }
}
